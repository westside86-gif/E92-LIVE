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

// Gleicher Stil wie die Live-Kachel: schräge Balken oben und unten, Auto in der Mitte
struct AmbientView: View {
    var body: some View {
        VStack(spacing: 4) {
            row(0)
            if let car = UIImage(named: "car_small.jpg") {
                Image(uiImage: car).resizable().scaledToFit()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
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
                    Slant().fill(item.color).frame(maxWidth: .infinity).frame(height: 34)
                }
                .buttonStyle(.plain)
            }
        }
    }
}

struct Slant: Shape {
    func path(in r: CGRect) -> Path {
        let lean = min(r.height * 0.3, 10)
        var p = Path()
        p.addLines([CGPoint(x: r.minX + lean, y: r.minY), CGPoint(x: r.maxX, y: r.minY),
                    CGPoint(x: r.maxX - lean, y: r.maxY), CGPoint(x: r.minX, y: r.maxY)])
        p.closeSubpath()
        return p
    }
}
