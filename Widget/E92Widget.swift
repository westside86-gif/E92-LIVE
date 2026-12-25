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
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("WASSER").font(.caption.bold())
                Spacer()
                Text(state.water.map { "\($0)°" } ?? "--").font(.title2.bold())
            }
            HStack(spacing: 2) {
                ForEach(0..<20, id: \.self) { i in
                    Rectangle()
                        .fill(color(i))
                        .transformEffect(CGAffineTransform(a: 1, b: 0, c: -0.2, d: 1, tx: 2, ty: 0))
                }
            }
            .frame(height: 16)
            Text("#\(state.count)").font(.caption2).foregroundStyle(.gray)
        }
        .foregroundStyle(.white)
        .padding(10)
    }

    private func color(_ i: Int) -> Color {
        guard let water = state.water, Double(i) * 7.5 < Double(water) else {
            return Color(white: 0.18)
        }
        if i < 7 { return Color(red: 0.31, green: 0.70, blue: 1.0) }
        if i < 14 { return Color(red: 0.16, green: 0.31, blue: 0.82) }
        return Color(red: 0.90, green: 0.15, blue: 0.16)
    }
}
