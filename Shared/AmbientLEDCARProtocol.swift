import Foundation

// Documented candidates for LEDCAR-01; not yet verified on LEDCAR-01-3174.
// Keep the two outputs distinct. No configuration, effect, password, or firmware commands.
enum LEDCAROutput: String, Codable, CaseIterable, Identifiable, Sendable {
    case lightBar, footwell
    var id: String { rawValue }
    var label: String { self == .lightBar ? "Lichtleisten (SPI)" : "Fußraum (RGB)" }
}

struct LEDCARProfile {
    static let advertisedName = "LEDCAR-01-3174"
    static let service = "FFE0"
    static let write = "FFE1"
    static let notify = "FFF4" // observed; no state decoder exists yet

    static func packet(command: AmbientCommand, desired: AmbientSettings, output: LEDCAROutput) -> Data {
        switch output {
        case .lightBar:
            switch command {
            case .togglePower:
                return Data([0x7B, 0xFF, 0x04, desired.isOn ? 1 : 0, 0xFF, 0xFF, 0xFF, 0xFF, 0xBF])
            case .select:
                let rgb = desired.preset.rgb
                return Data([0x7B, 0x00, 0x07, rgb.r, rgb.g, rgb.b, 0x00, 0xFF, 0xBF])
            case .adjustBrightness:
                let b = max(10, min(100, desired.brightness))
                return Data([0x7B, 0xFF, 0x01, UInt8(b * 32 / 100), UInt8(b), 0x01, 0xFF, 0xFF, 0xBF])
            }
        case .footwell:
            switch command {
            case .togglePower:
                return Data([0x7E, 0xFF, 0x04, desired.isOn ? 1 : 0, 0xFF, 0xFF, 0xFF, 0xFF, 0xEF])
            case .select:
                let rgb = desired.preset.rgb
                return Data([0x7E, 0xFF, 0x05, 0x03, rgb.r, rgb.g, rgb.b, 0xFF, 0xEF])
            case .adjustBrightness:
                let b = UInt8(max(10, min(100, desired.brightness)))
                return Data([0x7E, 0xFF, 0x01, b, 0x00, 0xFF, 0xFF, 0xFF, 0xEF])
            }
        }
    }
}

extension AmbientPreset {
    var rgb: (r: UInt8, g: UInt8, b: UInt8) {
        switch self {
        case .blue: return (0, 86, 255)
        case .red: return (255, 0, 0)
        case .purple: return (154, 0, 255)
        case .green: return (0, 255, 95)
        case .amber: return (255, 110, 0)
        case .white: return (255, 255, 255)
        }
    }
}

enum AmbientDelivery: String, Codable, Sendable {
    case notPaired, ready, sending, accepted, failed
}

struct AmbientSnapshot: Codable, Equatable, Sendable {
    var desired = AmbientSettings()
    var output: LEDCAROutput = .lightBar
    var delivery: AmbientDelivery = .notPaired
    var widgetEnabled = false
    var paired = false
    var message = "LED-Gerät zuerst in der App testen."
    var updatedAt = Date.distantPast
    // GATT acknowledgement is not proof of actual light state.
    var statusLabel: String {
        if delivery == .sending && Date().timeIntervalSince(updatedAt) > 20 { return "ZEITÜBERSCHREITUNG" }
        switch delivery {
        case .notPaired: return "NICHT EINGERICHTET"
        case .ready: return widgetEnabled ? "TESTBEREIT" : "APP-TEST"
        case .sending: return "SENDET …"
        case .accepted: return "GESENDET · SOLL"
        case .failed: return "BLE-FEHLER"
        }
    }
}
