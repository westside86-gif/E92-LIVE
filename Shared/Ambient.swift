import AppIntents
import CoreBluetooth
import SwiftUI

// Ambientebeleuchtung (LED-LAMP-Steuergerät LEDCAR-01, Dienst FFE0, Kanal FFE1)
struct AmbientColor: Identifiable {
    let id: Int
    let r, g, b: UInt8
    var color: Color { Color(red: Double(r) / 255, green: Double(g) / 255, blue: Double(b) / 255) }

    static let all = [
        AmbientColor(id: 0, r: 255, g: 90, b: 0),     // Orange
        AmbientColor(id: 1, r: 255, g: 0, b: 0),      // Rot
        AmbientColor(id: 2, r: 0, g: 140, b: 255),    // Hellblau
        AmbientColor(id: 3, r: 0, g: 0, b: 255),      // Blau
        AmbientColor(id: 4, r: 255, g: 255, b: 255),  // Weiß
        AmbientColor(id: 5, r: 150, g: 0, b: 255)     // Lila
    ]
    static let off = 6
}

// Läuft im Prozess der App, auch wenn der Knopf im Widget gedrückt wird
struct AmbientIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Ambientefarbe"

    @Parameter(title: "Farbe") var color: Int

    init() {}
    init(color: Int) { self.color = color }

    func perform() async throws -> some IntentResult {
        _ = await LightController.shared.send(color)
        return .result()
    }
}

// Verbinden, Befehl senden, wieder trennen
final class LightController: NSObject, CBCentralManagerDelegate, CBPeripheralDelegate {
    static let shared = LightController()

    private let queue = DispatchQueue(label: "de.e92.ambient")
    private let service = CBUUID(string: "FFE0")
    private let channel = CBUUID(string: "FFE1")
    private let key = "ambientDevice"
    private var central: CBCentralManager?
    private var peripheral: CBPeripheral?
    private var frames: [[UInt8]] = []
    private var done: ((Bool) -> Void)?
    private var attempt = 0

    func send(_ color: Int) async -> Bool {
        await withCheckedContinuation { continuation in
            queue.async { self.begin(color) { continuation.resume(returning: $0) } }
        }
    }

    // Das Steuergerät kennt je nach Ausgang den 7B- oder den 7E-Rahmen, deshalb beide
    private func commands(_ index: Int) -> [[UInt8]] {
        let c = AmbientColor.all.first { $0.id == index }
        let (r, g, b) = (c?.r ?? 0, c?.g ?? 0, c?.b ?? 0)
        var list: [[UInt8]] = []
        if c != nil {   // einschalten
            list.append([0x7B, 0xFF, 0x04, 0x03, 0xFF, 0xFF, 0xFF, 0xFF, 0xBF])
            list.append([0x7E, 0xFF, 0x04, 0x01, 0xFF, 0xFF, 0xFF, 0xFF, 0xEF])
        }
        // Aus = Farbe Schwarz
        list.append([0x7B, 0xFF, 0x07, r, g, b, 0x00, 0xFF, 0xBF])
        list.append([0x7E, 0xFF, 0x05, 0x03, r, g, b, 0xFF, 0xEF])
        return list
    }

    private func begin(_ color: Int, completion: @escaping (Bool) -> Void) {
        guard done == nil else { return completion(false) }
        frames = commands(color)
        done = completion
        attempt += 1
        let current = attempt
        queue.asyncAfter(deadline: .now() + 12) { [weak self] in
            guard let self, self.attempt == current, self.done != nil else { return }
            // gemerktes Gerät nicht erreichbar: beim nächsten Mal neu suchen
            UserDefaults.standard.removeObject(forKey: self.key)
            self.finish(false)
        }
        if let central {
            if central.state == .poweredOn { connect(central) }
        } else {
            central = CBCentralManager(delegate: self, queue: queue)
        }
    }

    private func connect(_ central: CBCentralManager) {
        if let text = UserDefaults.standard.string(forKey: key), let id = UUID(uuidString: text),
           let known = central.retrievePeripherals(withIdentifiers: [id]).first {
            peripheral = known
            known.delegate = self
            central.connect(known)
        } else {
            central.scanForPeripherals(withServices: [service])
        }
    }

    private func finish(_ ok: Bool) {
        guard let completion = done else { return }
        done = nil
        if central?.state == .poweredOn {
            central?.stopScan()
            if let peripheral { central?.cancelPeripheralConnection(peripheral) }
        }
        peripheral = nil
        completion(ok)
    }

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        guard done != nil else { return }
        if central.state == .poweredOn {
            connect(central)
        } else if central.state != .unknown && central.state != .resetting {
            finish(false)
        }
    }

    func centralManager(_ central: CBCentralManager, didDiscover p: CBPeripheral,
                        advertisementData: [String: Any], rssi RSSI: NSNumber) {
        let name = (advertisementData[CBAdvertisementDataLocalNameKey] as? String) ?? p.name ?? ""
        guard name.uppercased().hasPrefix("LEDCAR") else { return }
        central.stopScan()
        peripheral = p
        p.delegate = self
        central.connect(p)
    }

    func centralManager(_ central: CBCentralManager, didConnect p: CBPeripheral) {
        p.discoverServices([service])
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect p: CBPeripheral, error: Error?) {
        finish(false)
    }

    func peripheral(_ p: CBPeripheral, didDiscoverServices error: Error?) {
        guard let found = p.services?.first(where: { $0.uuid == service }) else { return finish(false) }
        p.discoverCharacteristics([channel], for: found)
    }

    func peripheral(_ p: CBPeripheral, didDiscoverCharacteristicsFor s: CBService, error: Error?) {
        guard let target = s.characteristics?.first(where: { $0.uuid == channel }) else { return finish(false) }
        let list = frames
        let current = attempt
        for (i, frame) in list.enumerated() {
            queue.asyncAfter(deadline: .now() + 0.12 * Double(i)) { [weak self] in
                guard self?.attempt == current, self?.done != nil else { return }
                p.writeValue(Data(frame), for: target, type: .withoutResponse)
            }
        }
        queue.asyncAfter(deadline: .now() + 0.12 * Double(list.count) + 0.3) { [weak self] in
            guard let self, self.attempt == current, self.done != nil else { return }
            UserDefaults.standard.set(p.identifier.uuidString, forKey: self.key)
            self.finish(true)
        }
    }
}
