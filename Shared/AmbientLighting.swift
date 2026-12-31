import Foundation

// Desired settings only; never evidence of a physical lamp state.
enum AmbientPreset: String, Codable, CaseIterable, Sendable {
    case blue, red, purple, green, amber, white

    var label: String {
        switch self {
        case .blue: return "Blau"
        case .red: return "Rot"
        case .purple: return "Violett"
        case .green: return "Grün"
        case .amber: return "Orange"
        case .white: return "Weiß"
        }
    }
}

enum AmbientCommand: Sendable {
    case togglePower
    case select(AmbientPreset)
    case adjustBrightness(Int)
}

struct AmbientSettings: Codable, Equatable, Sendable {
    var isOn = false
    var preset: AmbientPreset = .blue
    var brightness = 60

    mutating func apply(_ command: AmbientCommand) {
        switch command {
        case .togglePower: isOn.toggle()
        case .select(let value): preset = value
        case .adjustBrightness(let delta):
            // Avoid overflow even if called outside the intent UI.
            let step = max(-100, min(100, delta))
            brightness = max(10, min(100, max(10, min(100, brightness)) + step))
        }
    }
}

// Future hardware boundary. Implement only after confirming the actual LED
// controller, GATT service, characteristic, write type and packet protocol.
// A successful return must mean the implementation actually sent the settings;
// do not equate GATT acceptance with verified physical illumination.
protocol AmbientHardwareTransport: Sendable {
    func send(_ desired: AmbientSettings) async throws
}

enum AmbientHardwareError: Error, LocalizedError {
    case controllerNotIdentified

    var errorDescription: String? {
        "LED-Steuergerät noch nicht identifiziert. Keine Bluetooth-Befehle gesendet."
    }
}

// Deliberately fail closed: no scan, no connection, no write, no fake success.
struct UnconfiguredAmbientTransport: AmbientHardwareTransport {
    func send(_ desired: AmbientSettings) async throws {
        throw AmbientHardwareError.controllerNotIdentified
    }
}
