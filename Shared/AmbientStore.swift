import Foundation

// A live snapshot is shared between the app and widget by an App Group.
// Widget never writes hardware or silently falls back to local preview state.
enum AmbientStore {
    static let group = "group.de.e92.live.ambient"
    static let widgetKind = "de.e92.live.widget.ambient"
    private static let localKey = "e92.ambient.v02.local"
    private static var url: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)?
            .appendingPathComponent("ambient-v02.json")
    }
    static var sharedAvailable: Bool { url != nil }

    static func load(localFallback: Bool = false) -> AmbientSnapshot {
        let data: Data?
        if let url { data = try? Data(contentsOf: url) }
        else if localFallback { data = UserDefaults.standard.data(forKey: localKey) }
        else { data = nil }
        guard let data, var state = try? JSONDecoder().decode(AmbientSnapshot.self, from: data) else {
            return AmbientSnapshot()
        }
        state.desired.brightness = max(10, min(100, state.desired.brightness))
        return state
    }

    static func save(_ state: AmbientSnapshot, localFallback: Bool = false) throws {
        let data = try JSONEncoder().encode(state)
        if let url { try data.write(to: url, options: .atomic) }
        else if localFallback { UserDefaults.standard.set(data, forKey: localKey) }
        else { throw AmbientStoreError.groupMissing }
    }

    enum AmbientStoreError: LocalizedError {
        case groupMissing
        var errorDescription: String? { "App-Gruppe fehlt in der Signierung." }
    }
}
