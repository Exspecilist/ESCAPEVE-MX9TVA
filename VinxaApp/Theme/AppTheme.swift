// AppTheme.swift
// Coastal Scrapbook Design System — palette and typography helpers.

import SwiftUI

enum AppTheme {
    // MARK: - Coastal Paper Palette

    static let paperBase = Color(hex: "F2ECE1")
    static let paperCard = Color(hex: "FAF6EE")
    static let paperWarm = Color(hex: "EAE1D0")

    static let inkPrimary = Color(hex: "232220")
    static let inkSecondary = Color(hex: "57534E")
    static let inkMuted = Color(hex: "8A837A")

    static let steelSky = Color(hex: "7C93A6")
    static let coralReef = Color(hex: "E2725B")
    static let seaGlass = Color(hex: "88C9B9")
    static let deepOcean = Color(hex: "3B7A9E")
    static let sunWarm = Color(hex: "D9A066")
    static let leafGreen = Color(hex: "2E7D32")

    // MARK: - Gradients

    static let recordCardGradient = LinearGradient(
        colors: [
            Color(hex: "93C8B9"),
            Color(hex: "7CA7B3"),
            Color(hex: "6E8CA0")
        ],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let coralButtonGradient = LinearGradient(
        colors: [
            Color(hex: "EE8A72"),
            Color(hex: "E2725B"),
            Color(hex: "D45248")
        ],
        startPoint: .top,
        endPoint: .bottom
    )

    // MARK: - Typography

    static func displayFont(_ size: CGFloat, bold: Bool = false) -> Font {
        .custom(bold ? "Fraunces72pt-Bold" : "Fraunces72pt-Black", size: size)
    }

    static func handFont(_ size: CGFloat) -> Font {
        .custom("PatrickHand-Regular", size: size)
    }

    static func monoFont(_ size: CGFloat) -> Font {
        .system(size: size, weight: .semibold, design: .monospaced)
    }
}
