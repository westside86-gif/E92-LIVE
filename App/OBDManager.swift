import ActivityKit
import CoreBluetooth
import Foundation

final class OBDManager: NSObject, ObservableObject, CBCentralManagerDelegate, CBPeripheralDelegate {
    static let shared = OBDManager()   // App und Kurzbefehl benutzen dieselbe Messung
    var connected: Bool { peripheral?.state == .connected }
    @Published var status = "Bereit"
    @Published var water: Int?
    @Published var oil: Int?
    @Published var fuel: Int?
    @Published var consumption: Double?   // Ø l/100 km seit Start, berechnet
    @Published var count = 0
    @Published var lastReply = ""
    @Published var log = ""

    private var central: CBCentralManager?
    private var peripheral: CBPeripheral?
    private var writer: CBCharacteristic?
    private var notifier: CBCharacteristic?
    private var activity: Activity<E92Attributes>?
    private var buffer = ""
    private var setup: [String] = []
    private var lastOil = Date.distantPast

    private let basic = ["ATZ", "ATE0", "ATL0", "ATSP0"]
    // Öltemperatur gibt es nicht über Standard-OBD: kurz auf BMW-Diagnose umschalten,
    // die Motorsteuerung fragen (300E01) und danach wieder zurückstellen
    private let oilRead = [
        "ATSP6", "ATH1", "ATAL", "ATCEA12", "ATSH6F1", "ATCRA612",
        "ATFCSH6F1", "ATFCSD12300F02", "ATFCSM1", "ATST96",
        "300E01",
        "ATZ", "ATE0", "ATL0", "ATSP6"
    ]
    // Wasser, Tank, Tempo, Luftmasse, Lambda
    private let polls = ["0105", "010D", "0144", "0110", "012F"]
    private var pollIndex = 0
    private var speed = 0.0
    private var lambda = 1.0
    private var liters = 0.0
    private var kilometers = 0.0
    private var lastSample: Date?
    private var lastUpdate = Date.distantPast
    private var watchdog: DispatchWorkItem?
    private var ready = false
    @Published private(set) var running = false

    private func note(_ text: String) {
        DispatchQueue.main.async {
            self.log = (text + "\n" + self.log).prefix(6000).description
        }
    }

    func start() {
        guard !running else { return }
        running = true
        liters = 0
        kilometers = 0
        lastSample = nil
        consumption = nil
        startActivity()
        if let central { scan(central) } else { central = CBCentralManager(delegate: self, queue: nil) }
    }

    // Beim Öffnen der App: sofort messen; eine abgelaufene Kachel neu anlegen
    func resume() {
        guard running else { return start() }
        if let last = lastSample, Date().timeIntervalSince(last) > 1800 {
            // neue Fahrt: Verbrauch neu berechnen
            liters = 0
            kilometers = 0
            consumption = nil
        }
        if activity?.activityState != .active { startActivity() }
    }

    func stop() {
        running = false
        watchdog?.cancel()
        central?.stopScan()
        if let peripheral { central?.cancelPeripheralConnection(peripheral) }
        peripheral = nil
        let old = activity
        activity = nil
        Task { await old?.end(nil, dismissalPolicy: .immediate) }
        status = "Gestoppt"
    }

    private func startActivity() {
        // alte Kacheln aus früheren Starts entfernen
        let stale = Activity<E92Attributes>.activities
        Task { for old in stale { await old.end(nil, dismissalPolicy: .immediate) } }
        do {
            activity = try Activity.request(
                attributes: E92Attributes(),
                content: ActivityContent(state: .init(water: nil, count: 0), staleDate: nil))
        } catch {
            status = "Live-Aktivität: \(error.localizedDescription)"
        }
    }

    private func scan(_ central: CBCentralManager) {
        guard running, central.state == .poweredOn else { return }
        status = "Suche Adapter..."
        // Im Hintergrund findet iOS nichts durch Suchen: den gemerkten Adapter direkt verbinden
        if let text = UserDefaults.standard.string(forKey: "adapter"), let id = UUID(uuidString: text),
           let known = central.retrievePeripherals(withIdentifiers: [id]).first {
            peripheral = known
            known.delegate = self
            central.connect(known)
        }
        central.scanForPeripherals(withServices: nil)
    }

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        if central.state == .poweredOn { scan(central) } else { status = "Bitte Bluetooth aktivieren" }
    }

    func centralManager(_ central: CBCentralManager, didDiscover p: CBPeripheral,
                        advertisementData: [String: Any], rssi RSSI: NSNumber) {
        let name = (p.name ?? "").uppercased()
        guard name.contains("VEEPEAK") || name.contains("OBD") else { return }
        central.stopScan()
        peripheral = p
        p.delegate = self
        status = "Verbinde mit \(p.name ?? "Adapter")..."
        note("Gefunden: \(p.name ?? "?")")
        central.connect(p)
    }

    func centralManager(_ central: CBCentralManager, didConnect p: CBPeripheral) {
        central.stopScan()
        UserDefaults.standard.set(p.identifier.uuidString, forKey: "adapter")
        writer = nil
        notifier = nil
        ready = false
        note("Verbunden, suche Dienste")
        p.discoverServices(nil)
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect p: CBPeripheral, error: Error?) {
        if running { central.connect(p) }
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral p: CBPeripheral, error: Error?) {
        watchdog?.cancel()
        if running {
            status = "Verbindung verloren, neuer Versuch..."
            central.connect(p)
        }
    }

    func peripheral(_ p: CBPeripheral, didDiscoverServices error: Error?) {
        p.services?.forEach { p.discoverCharacteristics(nil, for: $0) }
    }

    func peripheral(_ p: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        let all = service.characteristics ?? []
        guard writer == nil,
              let n = all.first(where: { $0.uuid == CBUUID(string: "FFF1") }),
              let w = all.first(where: { $0.uuid == CBUUID(string: "FFF2") }) else { return }
        notifier = n
        writer = w
        note("Nutze Kanal FFF1/FFF2")
        p.setNotifyValue(true, for: n)
    }

    func peripheral(_ p: CBPeripheral, didUpdateNotificationStateFor c: CBCharacteristic, error: Error?) {
        guard c.uuid == notifier?.uuid, c.isNotifying, !ready else { return }
        ready = true
        status = "Verbunden"
        buffer = ""
        setup = basic
        lastOil = Date().addingTimeInterval(-15)   // erste Ölabfrage nach ca. 5 Sekunden
        sendNext()
    }

    private func sendNext() {
        guard running, let p = peripheral, p.state == .connected, let writer else { return }
        // alle 20 Sekunden die Öltemperatur holen
        if setup.isEmpty, pollIndex == 0, Date().timeIntervalSince(lastOil) >= 20 {
            lastOil = Date()
            setup = oilRead
        }
        let command = setup.first ?? polls[pollIndex]
        let type: CBCharacteristicWriteType =
            writer.properties.contains(.writeWithoutResponse) ? .withoutResponse : .withResponse
        note("Sende \(command)")
        p.writeValue(Data((command + "\r").utf8), for: writer, type: type)
        watchdog?.cancel()
        let item = DispatchWorkItem { [weak self] in
            self?.note("Keine Antwort, neuer Versuch")
            self?.buffer = ""
            if let self, !self.setup.isEmpty { self.finish(command, "TIMEOUT") }
            self?.sendNext()
        }
        watchdog = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 8, execute: item)
    }

    func peripheral(_ p: CBPeripheral, didUpdateValueFor c: CBCharacteristic, error: Error?) {
        guard let data = c.value else { return }
        buffer += String(decoding: data, as: UTF8.self)
        guard buffer.contains(">") else { return }
        let reply = buffer.replacingOccurrences(of: ">", with: "")
        buffer = ""
        watchdog?.cancel()
        lastReply = reply.trimmingCharacters(in: .whitespacesAndNewlines)
        note("Antwort: \(lastReply)")
        if let command = setup.first {
            finish(command, lastReply)
        } else {
            parse(reply)
        }
        let item = DispatchWorkItem { [weak self] in self?.sendNext() }
        watchdog = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15, execute: item)
    }

    private func finish(_ command: String, _ answer: String) {
        setup.removeFirst()
        guard command == "300E01" else { return }
        // Antwort: ... 70 0E 01 hh ll ... -> Öltemperatur = (hh ll) * 0,1 °C
        let hex = answer.replacingOccurrences(of: " ", with: "")
        guard let raw = bytes(hex, "700E01", 2) else { return }
        let celsius = Int((Double(raw) / 10).rounded())
        guard celsius < 180 else { return }
        oil = celsius
        updateTile()
    }

    private func parse(_ reply: String) {
        let hex = reply.replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "\r", with: "")
            .replacingOccurrences(of: "\n", with: "")
        pollIndex = (pollIndex + 1) % polls.count
        if let a = bytes(hex, "4105", 1) {
            water = a - 40
        } else if let a = bytes(hex, "412F", 1) {
            fuel = Int((Double(a) * 63 / 255).rounded())   // 63-Liter-Tank
        } else if let a = bytes(hex, "410D", 1) {
            speed = Double(a)
        } else if let ab = bytes(hex, "4144", 2) {
            let value = Double(ab) * 2 / 65536
            if value > 0.5 { lambda = value }
        } else if let ab = bytes(hex, "4110", 2) {
            addSample(airGramsPerSecond: Double(ab) / 100)
        } else {
            return
        }
        updateTile()
    }

    private func updateTile() {
        // Kachel höchstens einmal pro Sekunde erneuern
        guard Date().timeIntervalSince(lastUpdate) >= 1 else { return }
        lastUpdate = Date()
        count += 1
        let state = E92Attributes.ContentState(water: water, count: count, oil: oil, fuel: fuel, consumption: consumption)
        let current = activity
        Task { await current?.update(ActivityContent(state: state, staleDate: nil)) }
    }

    private func bytes(_ hex: String, _ prefix: String, _ length: Int) -> Int? {
        guard let range = hex.range(of: prefix) else { return nil }
        let digits = hex[range.upperBound...].prefix(length * 2)
        guard digits.count == length * 2 else { return nil }
        return Int(digits, radix: 16)
    }

    // Verbrauch aus Luftmasse: Sprit = Luft / (14,7 * Lambda), Benzin ca. 745 g/l
    private func addSample(airGramsPerSecond air: Double) {
        let now = Date()
        defer { lastSample = now }
        guard let last = lastSample else { return }
        let seconds = now.timeIntervalSince(last)
        guard seconds < 10 else { return }
        liters += air / (14.7 * lambda) / 745 * seconds
        kilometers += speed * seconds / 3600
        if kilometers >= 0.5 { consumption = liters / kilometers * 100 }
    }
}
