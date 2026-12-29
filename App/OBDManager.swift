import ActivityKit
import CoreBluetooth
import Foundation
import UIKit

final class OBDManager: NSObject, ObservableObject, CBCentralManagerDelegate, CBPeripheralDelegate {
    @Published var status = "Bereit"
    @Published var water: Int?
    @Published var fuel: Int?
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
    private var report = ""
    private var testing = false

    private let basic = ["ATZ", "ATE0", "ATL0", "ATSP0"]
    // Einmaliger Test nach dem Verbinden: Suche nach der Öltemperatur
    private let test = [
        "0105",
        "ATSP6", "ATH1", "ATAL", "ATCEA12", "ATSH6F1", "ATCRA612",
        "ATFCSH6F1", "ATFCSD12300F02", "ATFCSM1", "ATST96",
        "300E01", "300C01"
    ]
    private var askFuel = false
    private var watchdog: DispatchWorkItem?
    private var ready = false
    private var running = false

    private func note(_ text: String) {
        DispatchQueue.main.async {
            self.log = (text + "\n" + self.log).prefix(6000).description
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
        report = "E92 Test 3\n"
        testing = true
        setup = basic + test + basic
        sendNext()
    }

    private func sendNext() {
        guard running, let p = peripheral, p.state == .connected, let writer else { return }
        let command = setup.first ?? (askFuel ? "012F" : "0105")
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
        DispatchQueue.main.asyncAfter(deadline: .now() + 1, execute: item)
    }

    private func finish(_ command: String, _ answer: String) {
        setup.removeFirst()
        guard testing else { return }
        report += "\(command) -> \(answer.replacingOccurrences(of: "\r", with: " | "))\n"
        status = "Test läuft, noch \(setup.count) Schritte"
        if setup.isEmpty {
            testing = false
            UIPasteboard.general.string = report
            status = "Test fertig, Ergebnis kopiert"
        }
    }

    private func parse(_ reply: String) {
        let hex = reply.replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "\r", with: "")
            .replacingOccurrences(of: "\n", with: "")
        // abwechselnd Wasser und Tank abfragen
        askFuel.toggle()
        if let range = hex.range(of: "4105"),
           let value = Int(hex[range.upperBound...].prefix(2), radix: 16) {
            water = value - 40
        } else if let range = hex.range(of: "412F"),
                  let value = Int(hex[range.upperBound...].prefix(2), radix: 16) {
            fuel = Int((Double(value) * 63 / 255).rounded())   // 63-Liter-Tank
        } else {
            return
        }
        count += 1
        let state = E92Attributes.ContentState(water: water, count: count, fuel: fuel)
        let current = activity
        Task { await current?.update(ActivityContent(state: state, staleDate: nil)) }
    }
}
