import AppIntents
import Foundation
import WidgetKit

enum E92AmbientAction: String, AppEnum, CaseIterable {
    case power, blue, red, purple, green, amber, white, dim, brighten
    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Ambiente-Aktion"
    static var caseDisplayRepresentations: [Self: DisplayRepresentation] = [
        .power: "Ein/Aus", .blue: "Blau", .red: "Rot", .purple: "Violett", .green: "Grün",
        .amber: "Orange", .white: "Weiß", .dim: "Dunkler", .brighten: "Heller"
    ]
    var command: AmbientCommand {
        switch self {
        case .power: return .togglePower
        case .blue: return .select(.blue)
        case .red: return .select(.red)
        case .purple: return .select(.purple)
        case .green: return .select(.green)
        case .amber: return .select(.amber)
        case .white: return .select(.white)
        case .dim: return .adjustBrightness(-10)
        case .brighten: return .adjustBrightness(10)
        }
    }
}

struct E92AmbientIntent: AppIntent {
    static var title: LocalizedStringResource = "E92 Ambiente steuern"
    static var description = IntentDescription("Sendet eine getestete LED-Aktion an dein eigenes LEDCAR-Steuergerät.")
    static var openAppWhenRun = false
    @Parameter(title: "Aktion") var action: E92AmbientAction
    init() {}
    init(action: E92AmbientAction) { self.action = action }
    func perform() async throws -> some IntentResult {
        #if E92_HOST_APP
        await AmbientCommandController.shared.perform(action.command, fromWidget: true)
        #else
        // The extension must never instantiate CoreBluetooth. If iOS routes here,
        // reject explicitly rather than pretending to control the lamp.
        var snapshot = AmbientStore.load()
        snapshot.delivery = .failed
        snapshot.message = "App-Prozess nicht verfügbar. E92 Live am iPhone öffnen."
        snapshot.updatedAt = .now
        try? AmbientStore.save(snapshot)
        #endif
        WidgetCenter.shared.reloadTimelines(ofKind: AmbientStore.widgetKind)
        return .result()
    }
}

#if E92_HOST_APP
// BLE must run in the full app process. This API is available with Xcode 16.4.
// The system retains control of actual foreground/background availability.
@available(iOSApplicationExtension, unavailable)
extension E92AmbientIntent: ForegroundContinuableIntent {}
#endif
