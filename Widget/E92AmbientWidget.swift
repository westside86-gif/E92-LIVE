import AppIntents
import SwiftUI
import UIKit
import WidgetKit

private struct AmbientEntry: TimelineEntry {
    let date: Date
    let snapshot: AmbientSnapshot
    let sharedAvailable: Bool
}
private struct AmbientProvider: TimelineProvider {
    private func example() -> AmbientSnapshot {
        var state = AmbientSnapshot()
        state.desired = AmbientSettings(isOn: true)
        state.delivery = .ready; state.widgetEnabled = true; state.paired = true
        return state
    }
    func placeholder(in context: Context) -> AmbientEntry {
        AmbientEntry(date: .now, snapshot: example(), sharedAvailable: true)
    }
    func getSnapshot(in context: Context, completion: @escaping (AmbientEntry) -> Void) {
        completion(AmbientEntry(date: .now, snapshot: context.isPreview ? example() : AmbientStore.load(),
                                sharedAvailable: context.isPreview || AmbientStore.sharedAvailable))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<AmbientEntry>) -> Void) {
        let snapshot = AmbientStore.load()
        let now = Date()
        let entry = AmbientEntry(date: now, snapshot: snapshot, sharedAvailable: AmbientStore.sharedAvailable)
        // Clear a stale sending message on the next timeline opportunity.
        let next = snapshot.delivery == .sending ? TimelineReloadPolicy.after(now.addingTimeInterval(30)) : .never
        completion(Timeline(entries: [entry], policy: next))
    }
}

struct E92AmbientWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: AmbientStore.widgetKind, provider: AmbientProvider()) { entry in
            AmbientTile(entry: entry)
                .containerBackground(for: .widget) { Color(red: 14.0/255, green: 16.0/255, blue: 20.0/255) }
        }
        .configurationDisplayName("E92 Ambiente")
        .description("Farbbalken im E92-Look. LED-Steuerung nach App-Test und Freigabe.")
        .supportedFamilies([.systemSmall])
        .contentMarginsDisabled()
    }
}

private struct AmbientTile: View {
    let entry: AmbientEntry
    private var state: AmbientSnapshot { entry.snapshot }
    private var enabled: Bool { entry.sharedAvailable && state.widgetEnabled && state.paired }
    private let colors: [(AmbientPreset, E92AmbientAction)] = [
        (.blue, .blue), (.red, .red), (.purple, .purple),
        (.green, .green), (.amber, .amber), (.white, .white)
    ]
    private var accent: Color { tint(state.desired.preset) }
    private var status: String {
        if !entry.sharedAvailable { return "APP-GRUPPE FEHLT" }
        if !enabled { return "APP-TEST NÖTIG" }
        return state.statusLabel
    }

    var body: some View {
        VStack(spacing: 2) {
            HStack(spacing: 4) {
                Text("AMBIENTE").font(.system(size: 12, weight: .heavy, design: .monospaced))
                    .lineLimit(1).minimumScaleFactor(0.7)
                Spacer(minLength: 0)
                Button(intent: E92AmbientIntent(action: .power)) {
                    Image(systemName: "power")
                        .font(.system(size: 15, weight: .heavy))
                        .foregroundStyle(state.desired.isOn ? accent : .white.opacity(0.55))
                        .frame(width: 29, height: 23)
                        .contentShape(Rectangle())
                }.buttonStyle(.plain).disabled(!enabled)
                    .accessibilityLabel(state.desired.isOn ? "Soll ausschalten" : "Soll einschalten")
            }

            // Reuse the exact image from the existing E92 vehicle Live Activity.
            if let car = UIImage(named: "car_small.jpg") {
                Image(uiImage: car).resizable().scaledToFit()
                    .frame(maxWidth: .infinity, maxHeight: 26)
                    .accessibilityHidden(true)
            } else {
                Image(systemName: "car.side.fill").resizable().scaledToFit()
                    .frame(height: 24).foregroundStyle(.white.opacity(0.65))
                    .accessibilityHidden(true)
            }
            HStack(spacing: 1) {
                ForEach(0..<12, id: \.self) { index in
                    SlantedSegment()
                        .fill(state.desired.isOn && index < (state.desired.brightness * 12 + 99) / 100
                              ? accent : Color.white.opacity(0.14))
                }
            }.frame(height: 4).accessibilityHidden(true)

            // Three easily targetable groups per row; the entire group is a button.
            ForEach(0..<2, id: \.self) { row in
                HStack(spacing: 4) {
                    ForEach(0..<3, id: \.self) { column in
                        let item = colors[row * 3 + column]
                        colorBar(item.0, action: item.1)
                    }
                }
            }

            HStack(spacing: 4) {
                brightnessButton("minus", action: .dim, label: "Dunkler")
                Spacer(minLength: 0)
                Text("\(state.desired.brightness)%")
                    .font(.system(size: 12, weight: .heavy, design: .monospaced))
                    .accessibilityLabel("Sollhelligkeit \(state.desired.brightness) Prozent")
                Spacer(minLength: 0)
                brightnessButton("plus", action: .brighten, label: "Heller")
            }
            Text(status).font(.system(size: 8, weight: .bold, design: .monospaced))
                .foregroundStyle(state.delivery == .failed ? Color.orange : Color.white.opacity(0.65))
                .lineLimit(1).minimumScaleFactor(0.6)
        }
        .padding(5)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .foregroundStyle(.white)
        // CarPlay may remove the container background; maintain contrast locally.
        .background(Color(red: 14.0/255, green: 16.0/255, blue: 20.0/255))
    }

    private func colorBar(_ preset: AmbientPreset, action: E92AmbientAction) -> some View {
        let selected = state.desired.preset == preset
        return Button(intent: E92AmbientIntent(action: action)) {
            HStack(spacing: 1.5) {
                ForEach(0..<5, id: \.self) { _ in SlantedSegment().fill(tint(preset)) }
            }
            .padding(.horizontal, 4).padding(.vertical, 4)
            .frame(maxWidth: .infinity).frame(height: 20)
            .background(selected ? Color.white.opacity(0.17) : Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 3))
            .overlay { RoundedRectangle(cornerRadius: 3).strokeBorder(selected ? Color.white.opacity(0.9) : Color.clear, lineWidth: 1) }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).disabled(!enabled)
        .accessibilityLabel(preset.label).accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func brightnessButton(_ icon: String, action: E92AmbientAction, label: String) -> some View {
        Button(intent: E92AmbientIntent(action: action)) {
            Image(systemName: icon).font(.system(size: 12, weight: .bold))
                .frame(width: 30, height: 20)
                .background(Color.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 3))
                .contentShape(Rectangle())
        }.buttonStyle(.plain).disabled(!enabled).accessibilityLabel(label)
    }
    private func tint(_ preset: AmbientPreset) -> Color {
        let c = preset.rgb
        return Color(red: Double(c.r)/255, green: Double(c.g)/255, blue: Double(c.b)/255)
    }
}

private struct SlantedSegment: Shape {
    func path(in rect: CGRect) -> Path {
        let cut = min(rect.width * 0.42, rect.height * 0.32)
        var path = Path()
        path.move(to: CGPoint(x: rect.minX + cut, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX - cut, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY)); path.closeSubpath()
        return path
    }
}
