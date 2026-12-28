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
        VStack(spacing: 5) {
            row("ÖL", value: state.oil, unit: "°", max: 140)
            row("WASSER", value: state.water, unit: "°", max: 140)
            row("BENZIN", value: state.fuel, unit: " L", max: 63)
        }
        .foregroundStyle(.white)
        .padding(8)
    }

    private func row(_ title: String, value: Int?, unit: String, max: Double) -> some View {
        VStack(spacing: 1) {
            HStack {
                Text(title).font(.caption2.bold())
                Spacer()
                Text(value.map { "\($0)\(unit)" } ?? "--").font(.footnote.bold())
            }
            HStack(spacing: 2) {
                ForEach(0..<20, id: \.self) { i in
                    Rectangle()
                        .fill(color(i, value: value, max: max))
                        .transformEffect(CGAffineTransform(a: 1, b: 0, c: -0.3, d: 1, tx: 2, ty: 0))
                }
            }
            .frame(height: 8)
        }
    }

    private func color(_ i: Int, value: Int?, max: Double) -> Color {
        guard let value, Double(i) * max / 20 < Double(value) else {
            return Color(white: 0.18)
        }
        if i < 7 { return Color(red: 0.31, green: 0.70, blue: 1.0) }
        if i < 14 { return Color(red: 0.16, green: 0.31, blue: 0.82) }
        return Color(red: 0.90, green: 0.15, blue: 0.16)
    }
}
