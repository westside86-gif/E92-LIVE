import Foundation
@preconcurrency import CoreBluetooth

// One bounded BLE transaction. The OBD central manager is never touched.
@MainActor
final class AmbientBLETransport: NSObject, CBCentralManagerDelegate, CBPeripheralDelegate {
    enum Failure: LocalizedError {
        case busy, notPaired, bluetoothOff, unauthorized, unsupported, timeout, cancelled, connection, wrongProfile, writeRejected, missingDevice
        var errorDescription: String? {
            switch self {
            case .busy: return "LED-Aktion läuft bereits."
            case .notPaired: return "Gerät zuerst in der iPhone-App finden."
            case .bluetoothOff: return "Bluetooth ist ausgeschaltet."
            case .unauthorized: return "Bluetooth-Zugriff für E92 Live erlauben."
            case .unsupported: return "Bluetooth LE ist nicht verfügbar."
            case .timeout: return "LED-Gerät antwortet nicht. LED LAMP schließen."
            case .cancelled: return "Aktion abgebrochen."
            case .connection: return "Verbindung zum LED-Gerät fehlgeschlagen."
            case .wrongProfile: return "FFE0/FFE1/FFF4 stimmen nicht mit dem identifizierten LED-Gerät überein."
            case .writeRejected: return "Bluetooth-Schreibvorgang abgelehnt. Keine Wiederholung."
            case .missingDevice: return "Gespeichertes LED-Gerät nicht verfügbar. In der App neu suchen."
            }
        }
    }

    private let idKey = "e92.ambient.paired-peripheral.3174"
    private var central: CBCentralManager?
    private var peer: CBPeripheral?
    private var writer: CBCharacteristic?
    private var response: CheckedContinuation<Void, Error>?
    private var timeoutTask: Task<Void, Never>?
    private var writeTask: Task<Void, Never>?
    private var discoveringByName = false
    private var packet: Data?
    private var started = false
    private var awaitingWrite = false
    private var token = UUID()

    var hasPairedID: Bool { savedID != nil }
    private var savedID: UUID? { UserDefaults.standard.string(forKey: idKey).flatMap(UUID.init(uuidString:)) }

    func pair() async throws {
        try await transact(packet: nil, discovery: true)
    }
    func send(_ packet: Data) async throws {
        // Only a single, deliberate command from the typed encoder is permitted.
        guard packet.count == 9, savedID != nil else { throw Failure.notPaired }
        try await transact(packet: packet, discovery: false)
    }
    func forget() { UserDefaults.standard.removeObject(forKey: idKey) }

    private func transact(packet: Data?, discovery: Bool) async throws {
        guard response == nil else { throw Failure.busy }
        try Task.checkCancellation()
        let currentToken = UUID()
        token = currentToken
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                self.response = continuation
                self.discoveringByName = discovery
                self.packet = packet
                self.started = false
                self.awaitingWrite = false
                self.central = CBCentralManager(delegate: self, queue: .main, options: [CBCentralManagerOptionShowPowerAlertKey: false])
                self.timeoutTask = Task { @MainActor [weak self] in
                    do { try await Task.sleep(nanoseconds: 12_000_000_000) } catch { return }
                    guard let self, self.token == currentToken else { return }
                    self.finish(.failure(Failure.timeout))
                }
            }
        } onCancel: {
            Task { @MainActor [weak self] in
                guard let self, self.token == currentToken else { return }
                self.finish(.failure(Failure.cancelled))
            }
        }
    }

    func centralManagerDidUpdateState(_ manager: CBCentralManager) {
        guard manager === central, response != nil else { return }
        switch manager.state {
        case .poweredOn:
            guard !started else { return }
            started = true
            if discoveringByName {
                // Pairing is deliberately a foreground-only button, and the first
                // scan is restricted to the service actually observed in nRF Connect.
                manager.scanForPeripherals(withServices: [CBUUID(string: LEDCARProfile.service)])
            } else if let savedID,
                      let target = manager.retrievePeripherals(withIdentifiers: [savedID]).first {
                connect(target, using: manager)
            } else {
                finish(.failure(Failure.missingDevice))
            }
        case .poweredOff: finish(.failure(Failure.bluetoothOff))
        case .unauthorized: finish(.failure(Failure.unauthorized))
        case .unsupported: finish(.failure(Failure.unsupported))
        case .unknown, .resetting: break // deadline remains active
        @unknown default: finish(.failure(Failure.unsupported))
        }
    }

    func centralManager(_ manager: CBCentralManager, didDiscover peripheral: CBPeripheral,
                        advertisementData: [String: Any], rssi RSSI: NSNumber) {
        guard manager === central, response != nil, discoveringByName, peer == nil else { return }
        // Do not accept prefix-only matches, nearby LED controllers, VEEPEAK, CAR-KIT,
        // or an ambiguous cached 0000 name. Pin only the observed advertised device.
        let name = advertisementData[CBAdvertisementDataLocalNameKey] as? String ?? peripheral.name
        guard name == LEDCARProfile.advertisedName else { return }
        manager.stopScan()
        connect(peripheral, using: manager)
    }

    private func connect(_ peripheral: CBPeripheral, using manager: CBCentralManager) {
        peer = peripheral
        peripheral.delegate = self
        if peripheral.state == .connected {
            peripheral.discoverServices([CBUUID(string: LEDCARProfile.service)])
        } else {
            manager.connect(peripheral, options: nil)
        }
    }

    func centralManager(_ manager: CBCentralManager, didConnect peripheral: CBPeripheral) {
        guard manager === central, peripheral === peer, response != nil else { return }
        peripheral.discoverServices([CBUUID(string: LEDCARProfile.service)])
    }
    func centralManager(_ manager: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        guard manager === central, peripheral === peer else { return }
        finish(.failure(Failure.connection))
    }
    func centralManager(_ manager: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        guard manager === central, peripheral === peer else { return }
        finish(.failure(Failure.connection))
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        guard peripheral === peer, response != nil else { return }
        guard error == nil,
              let service = peripheral.services?.first(where: { $0.uuid == CBUUID(string: LEDCARProfile.service) }) else {
            finish(.failure(Failure.wrongProfile)); return
        }
        peripheral.discoverCharacteristics([CBUUID(string: LEDCARProfile.write), CBUUID(string: LEDCARProfile.notify)], for: service)
    }
    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        guard peripheral === peer, response != nil, service.uuid == CBUUID(string: LEDCARProfile.service), writer == nil else { return }
        guard error == nil,
              let writing = service.characteristics?.first(where: { $0.uuid == CBUUID(string: LEDCARProfile.write) && $0.properties.contains(.write) }),
              service.characteristics?.contains(where: { $0.uuid == CBUUID(string: LEDCARProfile.notify) && $0.properties.contains(.notify) }) == true else {
            finish(.failure(Failure.wrongProfile)); return
        }
        writer = writing
        if discoveringByName {
            // No data is sent during pairing/identification.
            UserDefaults.standard.set(peripheral.identifier.uuidString, forKey: idKey)
            finish(.success(()))
            return
        }
        guard peripheral.identifier == savedID, let packet else { finish(.failure(Failure.wrongProfile)); return }
        // Give the remote UART time after connecting. No password guess, no
        // configuration frame, no notification subscription, no automatic retries.
        let currentToken = token
        writeTask = Task { @MainActor [weak self] in
            do { try await Task.sleep(nanoseconds: 350_000_000) } catch { return }
            guard let self, self.token == currentToken, self.response != nil,
                  self.peer === peripheral, peripheral.state == .connected,
                  self.writer === writing else { return }
            self.awaitingWrite = true
            peripheral.writeValue(packet, for: writing, type: .withResponse)
        }
    }
    func peripheral(_ peripheral: CBPeripheral, didWriteValueFor characteristic: CBCharacteristic, error: Error?) {
        guard peripheral === peer, characteristic === writer, response != nil, awaitingWrite else { return }
        awaitingWrite = false
        if error != nil { finish(.failure(Failure.writeRejected)) }
        else { finish(.success(())) }
    }

    private func finish(_ result: Result<Void, Error>) {
        guard let continuation = response else { return }
        response = nil
        timeoutTask?.cancel(); timeoutTask = nil
        writeTask?.cancel(); writeTask = nil
        let oldManager = central
        let oldPeer = peer
        central = nil; peer = nil; writer = nil; packet = nil; awaitingWrite = false
        oldManager?.stopScan()
        if let oldPeer, oldPeer.state != .disconnected { oldManager?.cancelPeripheralConnection(oldPeer) }
        oldPeer?.delegate = nil
        oldManager?.delegate = nil
        continuation.resume(with: result)
    }
}
