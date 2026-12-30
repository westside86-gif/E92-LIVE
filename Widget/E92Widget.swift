import ActivityKit
import SwiftUI
import WidgetKit

@main
struct E92WidgetBundle: WidgetBundle {
    var body: some Widget { E92LiveActivity() }
}

struct E92LiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: E92Attributes.self) { context in
            TileView(state: context.state)
                .activityBackgroundTint(.black)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.bottom) { TileView(state: context.state) }
            } compactLeading: {
                Text("H2O")
            } compactTrailing: {
                Text(context.state.water.map { "\($0)°" } ?? "--")
            } minimal: {
                Text(context.state.water.map { "\($0)°" } ?? "--")
            }
        }
        .supplementalActivityFamilies([.small])
    }
}

struct TileView: View {
    let state: E92Attributes.ContentState

    var body: some View {
        VStack(spacing: 4) {
            row("ÖL", value: state.oil, unit: "°", max: 140)
            row("H2O", value: state.water, unit: "°", max: 140)
            row("TANK", value: state.fuel, unit: "L", max: 63)
            Text(state.consumption.map { String(format: "Ø %.1f l/100 km", $0) } ?? "Ø -- l/100 km")
                .font(.caption2.bold())
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
    }

    // eine Zeile: Name, Balken, Wert - passt in die flache CarPlay-Kachel
    private func row(_ title: String, value: Int?, unit: String, max: Double) -> some View {
        HStack(spacing: 6) {
            Text(title).font(.caption2.bold())
                .frame(width: 34, alignment: .leading)
            HStack(spacing: 1.5) {
                ForEach(0..<20, id: \.self) { i in
                    Rectangle()
                        .fill(color(i, value: value, max: max, reversed: title == "TANK"))
                        .transformEffect(CGAffineTransform(a: 1, b: 0, c: -0.3, d: 1, tx: 2, ty: 0))
                }
            }
            .frame(height: 11)
            Text(value.map { "\($0)\(unit)" } ?? "--").font(.footnote.bold())
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(width: 38, alignment: .trailing)
        }
    }

    private func color(_ i: Int, value: Int?, max: Double, reversed: Bool) -> Color {
        guard let value, Double(i) * max / 20 < Double(value) else {
            return Color.white.opacity(0.25)
        }
        // beim Tank andersherum: wenig Sprit = Rot
        let step = reversed ? 19 - i : i
        if step < 7 { return Color(red: 0.31, green: 0.70, blue: 1.0) }
        if step < 14 { return Color(red: 0.16, green: 0.31, blue: 0.82) }
        return Color(red: 0.90, green: 0.15, blue: 0.16)
    }
}
