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
