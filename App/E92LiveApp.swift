import SwiftUI

@main
struct E92LiveApp: App {
    @StateObject private var obd = OBDManager()

    var body: some Scene {
        WindowGroup {
            VStack(spacing: 24) {
                Text(obd.status).font(.headline)
                Text(obd.water.map { "\($0) °C" } ?? "-- °C")
                    .font(.system(size: 64, weight: .bold))
                Text("Aktualisierungen: \(obd.count)")
                Button("Start") { obd.start() }.buttonStyle(.borderedProminent)
                Button("Stopp") { obd.stop() }
                Text(obd.lastReply).font(.caption.monospaced()).foregroundStyle(.secondary)
            }
            .padding()
        }
    }
}
