import SwiftUI

@main
struct E92LiveApp: App {
    @StateObject private var obd = OBDManager()

    var body: some Scene {
        WindowGroup {
            VStack(spacing: 10) {
                Text(obd.status).font(.headline)
                HStack(spacing: 18) {
                    BarRow(title: "ÖL", text: "--", value: nil, max: 140)
                    BarRow(title: "WASSER", text: obd.water.map { "\($0) °C" } ?? "--",
                           value: obd.water.map(Double.init), max: 140)
                }
                HStack(spacing: 18) {
                    BarRow(title: "TANK", text: obd.fuel.map { "\($0) L" } ?? "--",
                           value: obd.fuel.map(Double.init), max: 63, reversed: true)
                    BarRow(title: "Ø l/100 km", text: obd.consumption.map { String(format: "%.1f", $0) } ?? "--",
                           value: obd.consumption, max: 20)
                }
                if let car = UIImage(named: "auto.jpg") {
                    Image(uiImage: car).resizable().scaledToFit()
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                }
                Button("Start") { obd.start() }.buttonStyle(.borderedProminent)
                Button("Stopp") { obd.stop() }
                ScrollView {
                    Text(obd.log).font(.caption2.monospaced()).foregroundStyle(.secondary)
                }
            }
            .padding()
            .background(Color.black.ignoresSafeArea())
            .preferredColorScheme(.dark)
        }
    }
}

// Balken in M-Farben; beim Tank andersherum (wenig Sprit = Rot)
struct BarRow: View {
    let title: String
    let text: String
    let value: Double?
    let max: Double
    var reversed = false

    var body: some View {
        VStack(spacing: 3) {
            HStack {
                Text(title).font(.caption.bold())
                Spacer()
                Text(text).font(.title3.bold())
            }
            HStack(spacing: 1.5) {
                ForEach(0..<20, id: \.self) { i in
                    Rectangle()
                        .fill(color(i))
                        .transformEffect(CGAffineTransform(a: 1, b: 0, c: -0.3, d: 1, tx: 2, ty: 0))
                }
            }
            .frame(height: 16)
        }
    }

    private func color(_ i: Int) -> Color {
        guard let value, Double(i) * max / 20 < value else {
            return Color.white.opacity(0.2)
        }
        let step = reversed ? 19 - i : i
        if step < 7 { return Color(red: 0.31, green: 0.70, blue: 1.0) }
        if step < 14 { return Color(red: 0.16, green: 0.31, blue: 0.82) }
        return Color(red: 0.90, green: 0.15, blue: 0.16)
    }
}
