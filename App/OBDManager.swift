import ActivityKit
import CoreBluetooth
import Foundation

final class OBDManager: NSObject, ObservableObject, CBCentralManagerDelegate, CBPeripheralDelegate {
    @Published var status = "Bereit"
    @Published var water: Int?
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
    private var watchdog: DispatchWorkItem?
    private var ready = false
    private var running = false

    private func note(_ text: String) {
        DispatchQueue.main.async {
            self.log = (text + "\n" + self.log).prefix(1200).description
        }
    }

    func start() {
        guard !running else { return }
        running = true
        startActivity()
        if let central { scan(central) } else { central = CBCentralManager(delegate: self, queue: nil) }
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
        for c in all {
            note("Kanal \(c.uuid.uuidString.prefix(8)) \(c.properties.rawValue)")
        }
        guard writer == nil else { return }
        let n = all.first { $0.properties.contains(.notify) }
        let w = all.first { $0.properties.contains(.write) || $0.properties.contains(.writeWithoutResponse) }
        guard let n, let w else { return }
        notifier = n
        writer = w
        note("Nutze Kanal \(w.uuid.uuidString.prefix(8))")
        p.setNotifyValue(true, for: n)
    }

    func peripheral(_ p: CBPeripheral, didUpdateNotificationStateFor c: CBCharacteristic, error: Error?) {
        guard c.uuid == notifier?.uuid, c.isNotifying, !ready else { return }
        ready = true
        status = "Verbunden"
        buffer = ""
        setup = ["ATZ", "ATE0", "ATL0", "ATSP0"]
        sendNext()
    }

    private func sendNext() {
        guard running, let p = peripheral, p.state == .connected, let writer else { return }
        let command = setup.first ?? "0105"
        let type: CBCharacteristicWriteType =
            writer.properties.contains(.writeWithoutResponse) ? .withoutResponse : .withResponse
        note("Sende \(command)")
        p.writeValue(Data((command + "\r").utf8), for: writer, type: type)
        watchdog?.cancel()
        let item = DispatchWorkItem { [weak self] in
            self?.note("Keine Antwort, neuer Versuch")
            self?.buffer = ""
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
        if !setup.isEmpty {
            setup.removeFirst()
        } else {
            parse(reply)
        }
        let item = DispatchWorkItem { [weak self] in self?.sendNext() }
        watchdog = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 1, execute: item)
    }

    private func parse(_ reply: String) {
        let hex = reply.replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "\r", with: "")
            .replacingOccurrences(of: "\n", with: "")
        guard let range = hex.range(of: "4105"),
              let value = Int(hex[range.upperBound...].prefix(2), radix: 16) else { return }
        water = value - 40
        count += 1
        let state = E92Attributes.ContentState(water: water, count: count)
        let current = activity
        Task { await current?.update(ActivityContent(state: state, staleDate: nil)) }
    }
}
