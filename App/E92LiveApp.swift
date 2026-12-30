import SwiftUI

@main
struct E92LiveApp: App {
    @StateObject private var obd = OBDManager()

    var body: some Scene {
        WindowGroup {
            VStack(spacing: 16) {
                Text(obd.status).font(.headline)
                Text(obd.water.map { "\($0) °C" } ?? "-- °C")
                    .font(.system(size: 64, weight: .bold))
                Text(obd.fuel.map { "Tank: \($0) L" } ?? "Tank: -- L").font(.title2)
                Text(obd.consumption.map { String(format: "Ø %.1f l/100 km", $0) } ?? "Ø -- l/100 km").font(.title2)
                Text("Aktualisierungen: \(obd.count)")
                Button("Start") { obd.start() }.buttonStyle(.borderedProminent)
                Button("Stopp") { obd.stop() }
                ScrollView {
                    Text(obd.log).font(.caption2.monospaced()).foregroundStyle(.secondary)
                }
            }
            .padding()
        }
    }
}
