import Foundation
import SwiftUI
import WidgetKit

@MainActor
final class AmbientCommandController: ObservableObject {
    static let shared = AmbientCommandController()
    private let transport = AmbientBLETransport()
    @Published private(set) var snapshot: AmbientSnapshot
    @Published private(set) var busy = false
    var canUseWidget: Bool { AmbientStore.sharedAvailable && transport.hasPairedID }
    // Successful GATT writes are insufficient to enable widget. App user must
    // visually verify three command classes on the selected physical output.
    @Published private(set) var testedPower = false
    @Published private(set) var testedColor = false
    @Published private(set) var testedBrightness = false
    private init() { snapshot = AmbientStore.load(localFallback: true) }

    func refresh() {
        guard !busy else { return }
        snapshot = AmbientStore.load(localFallback: true)
        if !transport.hasPairedID { snapshot.paired = false; snapshot.widgetEnabled = false }
    }
    func pair() async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        var state = snapshot
        state.widgetEnabled = false
        state.paired = false
        resetChecks()
        transport.forget()
        state.delivery = .sending; state.message = "Suche nur \(LEDCARProfile.advertisedName) …"
        guard publish(state) else { return }
        do {
            try await transport.pair()
            state.paired = true; state.delivery = .ready
            state.message = "LED-Profil erkannt. Noch keine Lichtbefehle gesendet."
        } catch { state.delivery = .failed; state.message = error.localizedDescription }
        _ = publish(state)
    }

    func setOutput(_ value: LEDCAROutput) {
        guard !busy, value != snapshot.output else { return }
        var state = snapshot
        state.output = value
        state.widgetEnabled = false
        state.delivery = state.paired ? .ready : .notPaired
        state.desired = AmbientSettings()
        state.message = "Ausgang geändert. Erneut im Stand testen."
        resetChecks()
        _ = publish(state)
    }

    func perform(_ command: AmbientCommand, fromWidget: Bool = false) async {
        guard !busy else { return } // never overlap BLE transactions
        refresh()
        var state = snapshot
        if fromWidget && (!canUseWidget || !state.widgetEnabled) { return }
        guard state.paired, transport.hasPairedID else {
            state.delivery = .failed; state.message = "Gerät zuerst finden."
            _ = publish(state); return
        }
        busy = true
        defer { busy = false }
        var desired = state.desired
        desired.apply(command)
        let packet = LEDCARProfile.packet(command: command, desired: desired, output: state.output)
        state.delivery = .sending; state.message = "Sende eine einzelne LED-Aktion …"
        guard publish(state) else { return }
        do {
            try await transport.send(packet)
            state.desired = desired
            state.delivery = .accepted
            state.message = "GATT bestätigt. Lichtzustand bitte am Fahrzeug prüfen."
            if !fromWidget {
                switch command {
                case .togglePower: testedPower = true
                case .select: testedColor = true
                case .adjustBrightness: testedBrightness = true
                }
            }
        } catch {
            state.delivery = .failed
            state.message = error.localizedDescription
        }
        _ = publish(state)
    }

    func enableWidgetAfterVisualCheck(_ enabled: Bool) {
        guard !busy else { return }
        var state = snapshot
        if enabled {
            guard canUseWidget, state.paired, testedPower, testedColor, testedBrightness else { return }
        }
        state.widgetEnabled = enabled
        state.message = enabled ? "Widget-Steuerung freigegeben. Anzeige ist Sollzustand." : "Widget-Steuerung gesperrt."
        _ = publish(state)
    }

    func forget() {
        guard !busy else { return }
        transport.forget(); resetChecks(); _ = publish(AmbientSnapshot())
    }

    @discardableResult
    private func publish(_ value: AmbientSnapshot) -> Bool {
        var state = value
        state.updatedAt = .now
        do { try AmbientStore.save(state, localFallback: true); snapshot = state }
        catch {
            state.widgetEnabled = false; state.delivery = .failed
            state.message = "Status konnte nicht gespeichert werden. \(error.localizedDescription)"
            snapshot = state
            WidgetCenter.shared.reloadTimelines(ofKind: AmbientStore.widgetKind)
            return false
        }
        WidgetCenter.shared.reloadTimelines(ofKind: AmbientStore.widgetKind)
        return true
    }
    private func resetChecks() { testedPower = false; testedColor = false; testedBrightness = false }
}
