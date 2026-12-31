import AppIntents
import Foundation
import SwiftUI
import WidgetKit

private let ambientWidgetKind = "de.e92.live.widget.ambient"

// Only the widget extension uses this store. No new App Group or signing
// entitlement is required for the local demo. The host app must NOT use this
// store as a cross-process communication channel for future hardware control.
private enum AmbientDemoStore {
    static let key = "e92.ambient.demo.settings.v1"

    static func read() -> AmbientSettings {
        guard let data = UserDefaults.standard.data(forKey: key),
              var settings = try? JSONDecoder().decode(AmbientSettings.self, from: data) else {
            return AmbientSettings()
        }
        settings.brightness = max(10, min(100, settings.brightness))
        return settings
    }

    static func write(_ settings: AmbientSettings) throws {
        UserDefaults.standard.set(try JSONEncoder().encode(settings), forKey: key)
    }
}

private actor AmbientDemoController {
    static let shared = AmbientDemoController()

    func perform(_ command: AmbientCommand) throws {
        var settings = AmbientDemoStore.read()
        settings.apply(command)
        try AmbientDemoStore.write(settings)
    }
}

enum E92AmbientAction: String, AppEnum {
    case power, blue, red, purple, green, amber, white, dim, brighten

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Ambiente-Aktion"
    static var caseDisplayRepresentations: [Self: DisplayRepresentation] = [
        .power: "Ein/Aus", .blue: "Blau", .red: "Rot", .purple: "Violett",
        .green: "Grün", .amber: "Orange", .white: "Weiß",
        .dim: "Dunkler", .brighten: "Heller"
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
    static var title: LocalizedStringResource = "Ambiente-Vorschau ändern"
    static var description = IntentDescription("Ändert die lokale Vorschau. Sendet keine Bluetooth-Befehle.")
    static var openAppWhenRun: Bool = false

    @Parameter(title: "Aktion") var action: E92AmbientAction

    init() {}
    init(action: E92AmbientAction) { self.action = action }

    func perform() async throws -> some IntentResult {
        try await AmbientDemoController.shared.perform(action.command)
        WidgetCenter.shared.reloadTimelines(ofKind: ambientWidgetKind)
        return .result()
    }
}

private struct AmbientEntry: TimelineEntry {
    let date: Date
    let settings: AmbientSettings
}

private struct AmbientProvider: TimelineProvider {
    func placeholder(in context: Context) -> AmbientEntry {
        AmbientEntry(date: .now, settings: AmbientSettings(isOn: true))
    }

    func getSnapshot(in context: Context, completion: @escaping (AmbientEntry) -> Void) {
        completion(AmbientEntry(date: .now, settings: context.isPreview
                               ? AmbientSettings(isOn: true) : AmbientDemoStore.read()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<AmbientEntry>) -> Void) {
        completion(Timeline(entries: [AmbientEntry(date: .now, settings: AmbientDemoStore.read())], policy: .never))
    }
}

struct E92AmbientWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: ambientWidgetKind, provider: AmbientProvider()) { entry in
            AmbientTile(settings: entry.settings)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("E92 Ambiente")
        .description("Farben und Helligkeit als Vorschau. Noch ohne LED-Verbindung.")
        .supportedFamilies([.systemSmall])
        .contentMarginsDisabled()
    }
}

private struct AmbientTile: View {
    let settings: AmbientSettings
    private let colors: [(AmbientPreset, E92AmbientAction)] = [
        (.blue, .blue), (.red, .red), (.purple, .purple),
        (.green, .green), (.amber, .amber), (.white, .white)
    ]

    private var accent: Color { tint(settings.preset) }

    var body: some View {
        VStack(spacing: 5) {
            HStack(spacing: 5) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("AMBIENTE").font(.system(size: 12, weight: .bold))
                    Text("VORSCHAU · \(settings.isOn ? "AN" : "AUS")")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .lineLimit(1).minimumScaleFactor(0.65)
                }
                Spacer(minLength: 0)
                Button(intent: E92AmbientIntent(action: .power)) {
                    Image(systemName: "power")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(settings.isOn ? accent : Color.secondary)
                        .frame(width: 30, height: 30)
                        .background(Color.primary.opacity(0.09), in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(settings.isOn ? "Vorschau ausschalten" : "Vorschau einschalten")
            }

            Capsule()
                .fill(settings.isOn ? accent.opacity(Double(settings.brightness) / 100) : Color.secondary.opacity(0.25))
                .frame(height: 4)
                .accessibilityHidden(true)

            ForEach(0..<2, id: \.self) { row in
                HStack(spacing: 5) {
                    ForEach(0..<3, id: \.self) { column in
                        let item = colors[row * 3 + column]
                        colorButton(item.0, action: item.1)
                    }
                }
            }

            HStack(spacing: 4) {
                brightnessButton("minus", action: .dim, label: "Vorschau dunkler")
                Spacer(minLength: 0)
                Text("\(settings.brightness)%")
                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                    .contentTransition(.numericText())
                    .accessibilityLabel("Vorschauhelligkeit \(settings.brightness) Prozent")
                Spacer(minLength: 0)
                brightnessButton("plus", action: .brighten, label: "Vorschau heller")
            }
        }
        .padding(9)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func colorButton(_ preset: AmbientPreset, action: E92AmbientAction) -> some View {
        let selected = settings.preset == preset
        return Button(intent: E92AmbientIntent(action: action)) {
            RoundedRectangle(cornerRadius: 7)
                .fill(tint(preset))
                .overlay {
                    if selected {
                        Image(systemName: "checkmark")
                            .font(.system(size: 11, weight: .heavy))
                            .foregroundStyle(preset == .white || preset == .green || preset == .amber ? Color.black : Color.white)
                    }
                }
                .frame(height: 25)
                .frame(maxWidth: .infinity)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Vorschaufarbe \(preset.label)")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func brightnessButton(_ icon: String, action: E92AmbientAction, label: String) -> some View {
        Button(intent: E92AmbientIntent(action: action)) {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .bold))
                .frame(width: 32, height: 25)
                .background(Color.primary.opacity(0.10), in: RoundedRectangle(cornerRadius: 7))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private func tint(_ preset: AmbientPreset) -> Color {
        switch preset {
        case .blue: return Color(red: 0.19, green: 0.46, blue: 0.96)
        case .red: return Color(red: 0.90, green: 0.16, blue: 0.20)
        case .purple: return Color(red: 0.57, green: 0.26, blue: 0.88)
        case .green: return Color(red: 0.19, green: 0.78, blue: 0.48)
        case .amber: return Color(red: 1.0, green: 0.58, blue: 0.15)
        case .white: return Color(red: 0.96, green: 0.96, blue: 0.98)
        }
    }
}
