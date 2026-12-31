import AppIntents
import SwiftUI
import WidgetKit

// Kleines Widget mit Farbknöpfen, auch für die CarPlay-Widget-Seite
struct AmbientWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "BMWAmbi", provider: AmbientProvider()) { entry in
            AmbientView(selected: entry.selected)
                .containerBackground(Color(red: 14 / 255, green: 16 / 255, blue: 20 / 255), for: .widget)
        }
        .configurationDisplayName("Ambiente")
        .description("Farbe der Ambientebeleuchtung wählen")
        .supportedFamilies([.systemSmall])
    }
}

struct AmbientEntry: TimelineEntry {
    let date: Date
    let selected: Int?
}

struct AmbientProvider: TimelineProvider {
    private var current: AmbientEntry { AmbientEntry(date: .now, selected: AmbientStore.color) }

    func placeholder(in context: Context) -> AmbientEntry { current }
    func getSnapshot(in context: Context, completion: @escaping (AmbientEntry) -> Void) {
        completion(current)
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<AmbientEntry>) -> Void) {
        completion(Timeline(entries: [current], policy: .never))
    }
}

// Schräge Farbbalken oben und unten, leuchtender Strich in der Mitte
struct AmbientView: View {
    let selected: Int?

    var body: some View {
        VStack(spacing: 4) {
            row(0)
            GlowLine(selected: selected)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            row(3)
            Button(intent: AmbientIntent(color: AmbientColor.off)) {
                Text("AUS").font(.system(size: 11, weight: .bold)).foregroundStyle(.white)
                    .frame(maxWidth: .infinity, minHeight: 22)
                    .background(Slant().fill(Color.white.opacity(0.25)))
            }
            .buttonStyle(.plain)
        }
    }

    private func row(_ start: Int) -> some View {
        HStack(spacing: 2) {
            ForEach(AmbientColor.all[start ..< start + 3]) { item in
                Button(intent: AmbientIntent(color: item.id)) {
                    Slant().fill(item.color).frame(maxWidth: .infinity).frame(height: 36)
                }
                .buttonStyle(.plain)
            }
        }
    }
}
