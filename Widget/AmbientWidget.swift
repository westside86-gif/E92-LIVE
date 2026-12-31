import AppIntents
import SwiftUI
import WidgetKit

// Kleines Widget mit Farbknöpfen, auch für die CarPlay-Widget-Seite
struct AmbientWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "E92Ambient", provider: AmbientProvider()) { _ in
            AmbientView()
                .containerBackground(Color(red: 14 / 255, green: 16 / 255, blue: 20 / 255), for: .widget)
        }
        .configurationDisplayName("Ambiente")
        .description("Farbe der Ambientebeleuchtung wählen")
        .supportedFamilies([.systemSmall])
    }
}

struct AmbientEntry: TimelineEntry {
    let date: Date
}

struct AmbientProvider: TimelineProvider {
    func placeholder(in context: Context) -> AmbientEntry { AmbientEntry(date: .now) }
    func getSnapshot(in context: Context, completion: @escaping (AmbientEntry) -> Void) {
        completion(AmbientEntry(date: .now))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<AmbientEntry>) -> Void) {
        completion(Timeline(entries: [AmbientEntry(date: .now)], policy: .never))
    }
}

struct AmbientView: View {
    var body: some View {
        VStack(spacing: 6) {
            ForEach([0, 3], id: \.self) { start in
                HStack(spacing: 6) {
                    ForEach(AmbientColor.all[start ..< start + 3]) { item in
                        Button(intent: AmbientIntent(color: item.id)) {
                            Circle().fill(item.color)
                                .overlay(Circle().stroke(Color.white.opacity(0.5), lineWidth: 2))
                                .aspectRatio(1, contentMode: .fit)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            Button(intent: AmbientIntent(color: AmbientColor.off)) {
                Text("AUS").font(.system(size: 14, weight: .heavy)).foregroundStyle(.white)
                    .frame(maxWidth: .infinity, minHeight: 30)
                    .overlay(Capsule().stroke(Color.white.opacity(0.5), lineWidth: 2))
            }
            .buttonStyle(.plain)
        }
    }
}
