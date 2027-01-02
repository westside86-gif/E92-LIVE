import AppIntents

// Für die Kurzbefehle-Automation "CarPlay wird verbunden": startet ohne die App zu öffnen
struct StartMessungIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Messung starten"

    @MainActor
    func perform() async throws -> some IntentResult {
        let obd = OBDManager.shared
        obd.resume()
        // kurz wach bleiben, bis der Adapter verbunden ist
        for _ in 0 ..< 40 {
            if obd.connected { break }
            try? await Task.sleep(nanoseconds: 500_000_000)
        }
        return .result()
    }
}
