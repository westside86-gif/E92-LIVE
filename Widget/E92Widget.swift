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
                .activityBackgroundTint(Color(red: 14 / 255, green: 16 / 255, blue: 20 / 255))
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.bottom) { TileView(state: context.state) }
            } compactLeading: {
                Image(systemName: "thermometer.and.liquid.waves")
            } compactTrailing: {
                Text(context.state.water.map { "\($0)°" } ?? "--")
            } minimal: {
                Text(context.state.water.map { "\($0)°" } ?? "--")
            }
        }
        .supplementalActivityFamilies([.small])
    }
}

// Vier große Werte in zwei Zeilen, ohne Auto, damit man sie beim Fahren gut lesen kann
struct TileView: View {
    let state: E92Attributes.ContentState

    var body: some View {
        VStack(spacing: 7) {
            HStack(spacing: 14) {
                cell("thermometer.and.liquid.waves", text: state.water.map { "\($0)°" },
                     value: state.water.map(Double.init), max: 140)
                cell("oilcan.fill", text: state.oil.map { "\($0)°" }, value: state.oil.map(Double.init), max: 140)
            }
            HStack(spacing: 14) {
                cell("fuelpump.fill", text: state.fuel.map { "\($0)L" }, value: state.fuel.map(Double.init),
                     max: 63, reversed: true)
                cell("gauge.medium", text: state.consumption.map { String(format: "%.1f", $0) },
                     value: state.consumption, max: 20)
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .frame(maxHeight: 110)
        .background(Color(red: 14 / 255, green: 16 / 255, blue: 20 / 255))
    }

    private func cell(_ symbol: String, text: String?, value: Double?, max: Double,
                      reversed: Bool = false) -> some View {
        VStack(spacing: 3) {
            HStack(spacing: 4) {
                Image(systemName: symbol).font(.system(size: 19, weight: .bold))
                Spacer(minLength: 0)
                Text(text ?? "--").font(.system(size: 27, weight: .bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            HStack(spacing: 1) {
                ForEach(0..<12, id: \.self) { i in
                    Rectangle()
                        .fill(color(i, value: value, max: max, reversed: reversed))
                        .transformEffect(CGAffineTransform(a: 1, b: 0, c: -0.3, d: 1, tx: 2, ty: 0))
                }
            }
            .frame(height: 7)
        }
    }

    private func color(_ i: Int, value: Double?, max: Double, reversed: Bool) -> Color {
        guard let value, Double(i) * max / 12 < value else {
            return Color.white.opacity(0.25)
        }
        // beim Tank andersherum: wenig Sprit = Rot
        let step = reversed ? 11 - i : i
        if step < 4 { return Color(red: 0.31, green: 0.70, blue: 1.0) }
        if step < 8 { return Color(red: 0.16, green: 0.31, blue: 0.82) }
        return Color(red: 0.90, green: 0.15, blue: 0.16)
    }
}
