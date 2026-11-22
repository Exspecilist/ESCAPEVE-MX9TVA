// VinxaTheme.swift
// Design tokens, color palette, and visual styles matching the Figma prototype.

import SwiftUI

enum VinxaTheme {
    // MARK: - Colors

    static let background = Color(hex: "05060A")
    static let recordingBackground = Color(hex: "06070B")
    static let cardBackground = Color(hex: "11131C")
    static let cardBackgroundHover = Color(hex: "161925")
    static let cardBorder = Color.white.opacity(0.07)
    static let cardBorderHover = Color.white.opacity(0.12)

    // Brand Accents
    static let teal = Color(hex: "19E6D1")
    static let brightTeal = Color(hex: "2CF5DF")
    static let cyan = Color(hex: "14C8E8")
    static let sky = Color(hex: "38BDF8")
    static let violet = Color(hex: "7C5CFF")
    static let deepViolet = Color(hex: "6B5BFF")
    static let lightViolet = Color(hex: "8B6BFF")
    static let recordingRed = Color(hex: "FF3B30")
    static let redGlow = Color(hex: "FF3B30").opacity(0.4)

    // Text hierarchy
    static let textPrimary = Color.white
    static let textSecondary = Color.white.opacity(0.55)
    static let textMuted = Color.white.opacity(0.38)
    static let textTeal = Color(hex: "8EF7EC")

    // MARK: - Gradients

    static let brandGradient = LinearGradient(
        colors: [teal, cyan, violet],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let recordButtonBorder = LinearGradient(
        stops: [
            .init(color: teal.opacity(0.92), location: 0),
            .init(color: sky.opacity(0.65), location: 0.46),
            .init(color: violet.opacity(0.95), location: 1.0)
        ],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let recordButtonInterior = LinearGradient(
        stops: [
            .init(color: Color(hex: "0E2229").opacity(0.92), location: 0),
            .init(color: Color(hex: "11182B").opacity(0.94), location: 0.5),
            .init(color: Color(hex: "1A1433").opacity(0.92), location: 1.0)
        ],
        startPoint: .leading,
        endPoint: .trailing
    )

    static let micPillGradient = LinearGradient(
        colors: [teal, violet],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let logoTileGradient = LinearGradient(
        colors: [Color(hex: "131726"), Color(hex: "090B12")],
        startPoint: .top,
        endPoint: .bottom
    )
}

// MARK: - Color Hex Initializer

extension Color {
    init(hex: String) {
        let hex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)
        let a, r, g, b: UInt64
        switch hex.count {
        case 3: // RGB (12-bit)
            (a, r, g, b) = (255, (int >> 8) * 17, (int >> 4 & 0xF) * 17, (int & 0xF) * 17)
        case 6: // RGB (24-bit)
            (a, r, g, b) = (255, int >> 16, int >> 8 & 0xFF, int & 0xFF)
        case 8: // ARGB (32-bit)
            (a, r, g, b) = (int >> 24, int >> 16 & 0xFF, int >> 8 & 0xFF, int & 0xFF)
        default:
            (a, r, g, b) = (255, 0, 0, 0)
        }
        self.init(
            .sRGB,
            red: Double(r) / 255,
            green: Double(g) / 255,
            blue: Double(b) / 255,
            opacity: Double(a) / 255
        )
    }
}
