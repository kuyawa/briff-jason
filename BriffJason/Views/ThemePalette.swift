import SwiftUI

extension AppTheme {
    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        let red = Double((hex >> 16) & 0xFF) / 255
        let green = Double((hex >> 8) & 0xFF) / 255
        let blue = Double(hex & 0xFF) / 255
        self.init(.sRGB, red: red, green: green, blue: blue, opacity: opacity)
    }
}

/// The native chrome's colours. The dark side is deep navy with vermilion
/// accents; the light side is warm drafting paper so reading data feels calm.
struct AppPalette {
    let scheme: ColorScheme

    var isDark: Bool { scheme == .dark }

    var canvas: Color {
        isDark ? Color(hex: 0x0B1119) : Color(hex: 0xF5F2EC)
    }

    var chrome: Color {
        isDark ? Color(hex: 0x0C121B) : Color(hex: 0xFCFAF6)
    }

    var sidebar: Color {
        isDark ? Color(hex: 0x0D1420) : Color(hex: 0xEFEBE3)
    }

    var card: Color {
        isDark ? Color(hex: 0x111A26) : Color(hex: 0xFCFAF6)
    }

    var cardSelected: Color {
        isDark ? Color(hex: 0x172535) : Color(hex: 0xFFFCF8)
    }

    var field: Color {
        isDark ? Color(hex: 0x09101A) : Color(hex: 0xF1ECE4)
    }

    var fieldHover: Color {
        isDark ? Color(hex: 0x142235) : Color(hex: 0xEAE3D9)
    }

    var border: Color {
        isDark ? Color(hex: 0x1E2A3B) : Color(hex: 0xDFD8CD)
    }

    var borderSubtle: Color {
        isDark ? Color(hex: 0x182333) : Color(hex: 0xEAE4DB)
    }

    var borderStrong: Color {
        isDark ? Color(hex: 0x304057) : Color(hex: 0xC8C0B2)
    }

    var text: Color {
        isDark ? Color(hex: 0xE3ECF8) : Color(hex: 0x1C2633)
    }

    var textSecondary: Color {
        isDark ? Color(hex: 0xB8C8DB) : Color(hex: 0x42546A)
    }

    var muted: Color {
        isDark ? Color(hex: 0x8C9EB7) : Color(hex: 0x637386)
    }

    var faint: Color {
        isDark ? Color(hex: 0x62758D) : Color(hex: 0x8A95A3)
    }

    var accent: Color {
        isDark ? Color(hex: 0xEE3348) : Color(hex: 0xD52B42)
    }

    var accentHover: Color {
        isDark ? Color(hex: 0xFF4B5F) : Color(hex: 0xBD2136)
    }

    var accentSoft: Color {
        isDark ? Color(hex: 0x2C1922) : Color(hex: 0xF9E7E9)
    }

    var onAccent: Color { .white }

    var link: Color {
        isDark ? Color(hex: 0xA9C1FF) : Color(hex: 0x2D54A2)
    }

    var success: Color {
        isDark ? Color(hex: 0x44CD8D) : Color(hex: 0x1A7F4B)
    }

    var warning: Color {
        isDark ? Color(hex: 0xFFC35B) : Color(hex: 0x986100)
    }

    var danger: Color {
        isDark ? Color(hex: 0xFF8A95) : Color(hex: 0xB42318)
    }

    var thumbCanvas: Color {
        isDark ? Color(hex: 0x0A111B) : Color(hex: 0xFAF7F1)
    }

    var shadow: Color {
        Color.black.opacity(isDark ? 0.34 : 0.12)
    }

    var scrim: Color {
        Color.black.opacity(isDark ? 0.42 : 0.10)
    }

    var hoverWhite: Color {
        isDark ? Color.white.opacity(0.055) : Color.black.opacity(0.045)
    }

    var editorSelection: NSColor {
        if isDark {
            return NSColor(srgbRed: 0.36, green: 0.53, blue: 0.94, alpha: 0.34)
        }
        return NSColor(srgbRed: 0.11, green: 0.23, blue: 0.53, alpha: 0.19)
    }
}
