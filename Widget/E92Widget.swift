import ActivityKit
import SwiftUI
import WidgetKit

@main
struct E92WidgetBundle: WidgetBundle {
    var body: some Widget {
        E92LiveActivity()
        E92AmbientWidget()
    }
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

// Oben und unten je eine Zeile Werte, dazwischen das Auto - nichts überlappt
struct TileView: View {
    let state: E92Attributes.ContentState

    var body: some View {
        VStack(spacing: 3) {
            HStack(spacing: 12) {
                cell("H2O", text: state.water.map { "\($0)°" }, value: state.water.map(Double.init), max: 140)
                cell("ÖL", text: state.oil.map { "\($0)°" }, value: state.oil.map(Double.init), max: 140)
            }
            if let car = UIImage(named: "car_small.jpg") {
                Image(uiImage: car).resizable().scaledToFit()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            HStack(spacing: 12) {
                cell("TANK", text: state.fuel.map { "\($0)L" }, value: state.fuel.map(Double.init),
                     max: 63, reversed: true)
                cell("Ø", text: state.consumption.map { String(format: "%.1f", $0) },
                     value: state.consumption, max: 20)
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .frame(maxHeight: 110)
        .background(Color(red: 14 / 255, green: 16 / 255, blue: 20 / 255))
    }

    private func cell(_ title: String, text: String?, value: Double?, max: Double,
                      reversed: Bool = false) -> some View {
        HStack(spacing: 4) {
            Text(title).font(.system(size: 10, weight: .bold))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(width: 34, alignment: .leading)
            HStack(spacing: 1) {
                ForEach(0..<12, id: \.self) { i in
                    Rectangle()
                        .fill(color(i, value: value, max: max, reversed: reversed))
                        .transformEffect(CGAffineTransform(a: 1, b: 0, c: -0.3, d: 1, tx: 2, ty: 0))
                }
            }
            .frame(height: 8)
            Text(text ?? "--").font(.system(size: 13, weight: .bold))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(width: 30, alignment: .trailing)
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
