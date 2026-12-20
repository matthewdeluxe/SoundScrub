import SwiftUI

extension Color {
    init(hex: UInt32) {
        self.init(.sRGB, red: Double((hex >> 16) & 0xff) / 255, green: Double((hex >> 8) & 0xff) / 255,
                  blue: Double(hex & 0xff) / 255, opacity: 1)
    }
}

/// Colors for the light "Studio" layout. Text pairs are at least 4.5:1 against their backgrounds.
enum Theme {
    static let background = Color(hex: 0xF6F5FF)
    static let sidebar = Color(hex: 0xECEAFB)
    static let selectedRow = Color(hex: 0xE4E2FB)
    static let border = Color(hex: 0xDAD8F2)
    static let indigo = Color(hex: 0x4F46E5)
    static let teal = Color(hex: 0x0F766E)
    static let text = Color(hex: 0x1F1B3A)
    static let secondaryText = Color(hex: 0x57547A)
    static let barMuted = Color(hex: 0xA5A1D6)
}

func formatDuration(_ seconds: Double) -> String {
    let t = Int(seconds.rounded())
    return t >= 3600 ? String(format: "%d:%02d:%02d", t / 3600, (t % 3600) / 60, t % 60)
                     : String(format: "%d:%02d", t / 60, t % 60)
}
