import SwiftUI

@main
struct E92LiveApp: App {
    @StateObject private var obd = OBDManager()

    var body: some Scene {
        WindowGroup {
            VStack(spacing: 10) {
                Text(obd.status).font(.headline)
                GeometryReader { geo in
                    Dashboard(obd: obd)
                        .scaleEffect(geo.size.width / 780, anchor: .topLeading)
                }
                .aspectRatio(780 / 660, contentMode: .fit)
                StartButton(running: obd.running) { obd.running ? obd.stop() : obd.start() }
                AmbientRow()
                Spacer(minLength: 0)
                // Protokoll nur bei Bedarf (für die Fehlersuche)
                DisclosureGroup("Protokoll") {
                    ScrollView {
                        Text(obd.log).font(.caption2.monospaced()).foregroundStyle(.secondary)
                    }
                    .frame(maxHeight: 150)
                }
                .font(.footnote)
                .tint(.secondary)
                .padding(.horizontal, 12)
            }
            .padding(8)
            .background(Dashboard.background.ignoresSafeArea())
            .preferredColorScheme(.dark)
        }
    }
}

// Farbknöpfe für die Ambientebeleuchtung
struct AmbientRow: View {
    @State private var message = "Ambiente (LED LAMP vorher schließen)"

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 10) {
                ForEach(AmbientColor.all) { item in
                    Button { send(item.id) } label: {
                        Circle().fill(item.color).frame(width: 38, height: 38)
                            .overlay(Circle().stroke(Color.white.opacity(0.5), lineWidth: 2))
                    }
                }
                Button { send(AmbientColor.off) } label: {
                    Text("AUS").font(.system(size: 11, weight: .heavy)).foregroundStyle(.white)
                        .frame(width: 38, height: 38)
                        .overlay(Circle().stroke(Color.white.opacity(0.5), lineWidth: 2))
                }
            }
            Text(message).font(.caption2).foregroundStyle(.secondary)
        }
    }

    private func send(_ color: Int) {
        message = "Sende..."
        Task { @MainActor in
            let ok = await LightController.shared.send(color)
            message = ok ? "Gesendet" : "Beleuchtung nicht gefunden"
        }
    }
}

// Runder Start-Stopp-Knopf mit Metallring; leuchtet rot, solange die Messung läuft
struct StartButton: View {
    let running: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle().fill(LinearGradient(colors: [Color(white: 0.85), Color(white: 0.25), Color(white: 0.6)],
                                             startPoint: .topLeading, endPoint: .bottomTrailing))
                Circle().fill(Color.black).padding(6)
                Circle().stroke(running ? Color(red: 0.90, green: 0.15, blue: 0.16)
                                        : Color(red: 0.31, green: 0.70, blue: 1.0), lineWidth: 3)
                    .padding(10)
                VStack(spacing: 2) {
                    Text("START").font(.system(size: 17, weight: .heavy))
                    Text("STOP").font(.system(size: 17, weight: .heavy))
                    Text("ENGINE").font(.system(size: 9, weight: .semibold)).tracking(2)
                }
                .foregroundStyle(.white)
            }
            .frame(width: 112, height: 112)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(running ? "Stopp" : "Start")
    }
}

// Auto in der Mitte, Werte in Rahmen, Linien zu den Bauteilen.
// Alles auf einer festen Fläche von 780 x 660, die auf die Bildschirmbreite skaliert wird.
struct Dashboard: View {
    @ObservedObject var obd: OBDManager
    static let background = Color(red: 14 / 255, green: 16 / 255, blue: 20 / 255)

    var body: some View {
        ZStack(alignment: .topLeading) {
            if let car = UIImage(named: "auto.jpg") {
                Image(uiImage: car).resizable()
                    .frame(width: 780, height: 225)
                    .offset(y: 205)
            }
            lines
            dot(x: 75, y: 312)
            dot(x: 218, y: 359)
            dot(x: 239, y: 327)
            dot(x: 506, y: 340)

            box(x: 12, y: 14, BarBox(title: "WASSER", text: obd.water.map { "\($0) °C" } ?? "--",
                                     value: obd.water.map(Double.init), max: 140))
            box(x: 392, y: 14, BarBox(title: "ÖL", text: obd.oil.map { "\($0) °C" } ?? "--",
                                      value: obd.oil.map(Double.init), max: 140))
            box(x: 12, y: 534, BarBox(title: "Ø l/100 km",
                                      text: obd.consumption.map { String(format: "%.1f", $0) } ?? "--",
                                      value: obd.consumption, max: 20))
            box(x: 392, y: 534, BarBox(title: "TANK", text: obd.fuel.map { "\($0) L" } ?? "--",
                                       value: obd.fuel.map(Double.init), max: 63, reversed: true))
        }
        .frame(width: 780, height: 660, alignment: .topLeading)
    }

    private var lines: some View {
        Path { p in
            // Wasser: Kühler
            p.addLines([CGPoint(x: 75, y: 312), CGPoint(x: 75, y: 160),
                        CGPoint(x: 200, y: 160), CGPoint(x: 200, y: 120)])
            // Öl: Motor
            p.addLines([CGPoint(x: 218, y: 359), CGPoint(x: 218, y: 172),
                        CGPoint(x: 580, y: 172), CGPoint(x: 580, y: 120)])
            // Verbrauch: Motor
            p.addLines([CGPoint(x: 239, y: 327), CGPoint(x: 239, y: 488),
                        CGPoint(x: 200, y: 488), CGPoint(x: 200, y: 534)])
            // Tank: unter der Rückbank
            p.addLines([CGPoint(x: 506, y: 340), CGPoint(x: 506, y: 505),
                        CGPoint(x: 580, y: 505), CGPoint(x: 580, y: 534)])
        }
        .stroke(Color.white, lineWidth: 3)
    }

    private func dot(x: CGFloat, y: CGFloat) -> some View {
        Circle()
            .fill(Color(red: 0.90, green: 0.15, blue: 0.16))
            .overlay(Circle().stroke(Color.white, lineWidth: 2))
            .frame(width: 13, height: 13)
            .position(x: x, y: y)
    }

    private func box(x: CGFloat, y: CGFloat, _ content: BarBox) -> some View {
        content
            .frame(width: 376, height: 106)
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color.white, lineWidth: 3))
            .offset(x: x, y: y)
    }
}

// Balken in M-Farben; beim Tank andersherum (wenig Sprit = Rot)
struct BarBox: View {
    let title: String
    let text: String
    let value: Double?
    let max: Double
    var reversed = false

    var body: some View {
        VStack(spacing: 6) {
            HStack {
                Text(title).font(.system(size: 24, weight: .bold))
                Spacer()
                Text(text).font(.system(size: 38, weight: .bold))
            }
            HStack(spacing: 3) {
                ForEach(0..<20, id: \.self) { i in
                    Rectangle()
                        .fill(color(i))
                        .transformEffect(CGAffineTransform(a: 1, b: 0, c: -0.2, d: 1, tx: 3, ty: 0))
                }
            }
            .frame(height: 28)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 16)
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
