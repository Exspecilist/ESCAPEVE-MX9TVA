// VinxaLogoView.swift
// Recreates the exact faceted geometric Vinxa logo from the Figma design system.

import SwiftUI

struct VinxaLogoView: View {
    var size: CGFloat = 84
    var glow: GlowLevel = .intense
    var withTile: Bool = false

    enum GlowLevel {
        case intense, subtle, none
    }

    var body: some View {
        if withTile {
            tileContainer
        } else {
            logoMarkWithGlow
        }
    }

    // MARK: - Logo Mark + Ambient Glows

    private var logoMarkWithGlow: some View {
        ZStack {
            if glow == .intense {
                // Wide ambient diffuse radial glow
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [
                                VinxaTheme.teal.opacity(0.42),
                                VinxaTheme.violet.opacity(0.36),
                                Color.clear
                            ],
                            center: .center,
                            startRadius: 0,
                            endRadius: size * 0.9
                        )
                    )
                    .frame(width: size * 1.6, height: size * 1.6)
                    .blur(radius: size * 0.35)

                // Tight core glow
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [VinxaTheme.teal.opacity(0.35), VinxaTheme.violet.opacity(0.35)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: size * 1.15, height: size * 1.15)
                    .blur(radius: size * 0.15)
            } else if glow == .subtle {
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [
                                VinxaTheme.teal.opacity(0.32),
                                VinxaTheme.violet.opacity(0.28),
                                Color.clear
                            ],
                            center: .center,
                            startRadius: 0,
                            endRadius: size * 0.7
                        )
                    )
                    .frame(width: size * 1.3, height: size * 1.3)
                    .blur(radius: size * 0.22)
            }

            // The vector geometry
            VectorLogo(size: size)
        }
        .frame(width: size, height: size)
    }

    // MARK: - Tile Container (iOS App Icon / Card Icon Style)

    private var tileContainer: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.225, style: .continuous)
                .fill(VinxaTheme.logoTileGradient)
                .overlay(
                    RoundedRectangle(cornerRadius: size * 0.225, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.15), lineWidth: 1)
                )
                .shadow(color: Color.black.opacity(0.6), radius: size * 0.2, x: 0, y: size * 0.08)

            // Radial highlights on tile
            RoundedRectangle(cornerRadius: size * 0.225, style: .continuous)
                .fill(
                    RadialGradient(
                        colors: [VinxaTheme.teal.opacity(0.24), Color.clear],
                        center: .topLeading,
                        startRadius: 0,
                        endRadius: size * 0.6
                    )
                )

            VectorLogo(size: size * 0.74)
        }
        .frame(width: size, height: size)
    }
}

// MARK: - Vector Logo Geometry (120x120 viewBox)

private struct VectorLogo: View {
    let size: CGFloat

    var body: some View {
        Canvas { context, canvasSize in
            let scale = canvasSize.width / 120.0

            // 1. Outer subtle hexagon halo ring
            var hexPath = Path()
            hexPath.move(to: CGPoint(x: 60 * scale, y: 10 * scale))
            hexPath.addLine(to: CGPoint(x: 101 * scale, y: 33.5 * scale))
            hexPath.addLine(to: CGPoint(x: 101 * scale, y: 80.5 * scale))
            hexPath.addLine(to: CGPoint(x: 60 * scale, y: 104 * scale))
            hexPath.addLine(to: CGPoint(x: 19 * scale, y: 80.5 * scale))
            hexPath.addLine(to: CGPoint(x: 19 * scale, y: 33.5 * scale))
            hexPath.closeSubpath()

            context.stroke(
                hexPath,
                with: .color(Color.white.opacity(0.22)),
                lineWidth: 1.25 * scale
            )

            // 2. Left Faceted Ribbon (V-Wing)
            // M23 29.5 C21.2 26.2 23.6 22 27.4 22 H42.2 C44.4 22 46.4 23.2 47.4 25.2 L66.8 63.4 L56.8 83.2 C54.9 87 49.5 87 47.6 83.2 L23 29.5 Z
            var leftRibbon = Path()
            leftRibbon.move(to: CGPoint(x: 23 * scale, y: 29.5 * scale))
            leftRibbon.addCurve(
                to: CGPoint(x: 27.4 * scale, y: 22 * scale),
                control1: CGPoint(x: 21.2 * scale, y: 26.2 * scale),
                control2: CGPoint(x: 23.6 * scale, y: 22 * scale)
            )
            leftRibbon.addLine(to: CGPoint(x: 42.2 * scale, y: 22 * scale))
            leftRibbon.addCurve(
                to: CGPoint(x: 47.4 * scale, y: 25.2 * scale),
                control1: CGPoint(x: 44.4 * scale, y: 22 * scale),
                control2: CGPoint(x: 46.4 * scale, y: 23.2 * scale)
            )
            leftRibbon.addLine(to: CGPoint(x: 66.8 * scale, y: 63.4 * scale))
            leftRibbon.addLine(to: CGPoint(x: 56.8 * scale, y: 83.2 * scale))
            leftRibbon.addCurve(
                to: CGPoint(x: 47.6 * scale, y: 83.2 * scale),
                control1: CGPoint(x: 54.9 * scale, y: 87 * scale),
                control2: CGPoint(x: 49.5 * scale, y: 87 * scale)
            )
            leftRibbon.closeSubpath()

            let leftGradient = Gradient(colors: [
                Color(hex: "2CF5DF"),
                Color(hex: "14C8E8"),
                Color(hex: "6B5BFF")
            ])
            context.fill(
                leftRibbon,
                with: .linearGradient(
                    leftGradient,
                    startPoint: CGPoint(x: 18 * scale, y: 20 * scale),
                    endPoint: CGPoint(x: 66 * scale, y: 100 * scale)
                )
            )

            // 3. Right Interlocking Faceted Ribbon
            // M97 29.5 C98.8 26.2 96.4 22 92.6 22 H77.8 C75.6 22 73.6 23.2 72.6 25.2 L49.8 70.6 L55.5 92.2 C56.8 97.1 63.2 97.1 64.5 92.2 L97 29.5 Z
            var rightRibbon = Path()
            rightRibbon.move(to: CGPoint(x: 97 * scale, y: 29.5 * scale))
            rightRibbon.addCurve(
                to: CGPoint(x: 92.6 * scale, y: 22 * scale),
                control1: CGPoint(x: 98.8 * scale, y: 26.2 * scale),
                control2: CGPoint(x: 96.4 * scale, y: 22 * scale)
            )
            rightRibbon.addLine(to: CGPoint(x: 77.8 * scale, y: 22 * scale))
            rightRibbon.addCurve(
                to: CGPoint(x: 72.6 * scale, y: 25.2 * scale),
                control1: CGPoint(x: 75.6 * scale, y: 22 * scale),
                control2: CGPoint(x: 73.6 * scale, y: 23.2 * scale)
            )
            rightRibbon.addLine(to: CGPoint(x: 49.8 * scale, y: 70.6 * scale))
            rightRibbon.addLine(to: CGPoint(x: 55.5 * scale, y: 92.2 * scale))
            rightRibbon.addCurve(
                to: CGPoint(x: 64.5 * scale, y: 92.2 * scale),
                control1: CGPoint(x: 56.8 * scale, y: 97.1 * scale),
                control2: CGPoint(x: 63.2 * scale, y: 97.1 * scale)
            )
            rightRibbon.closeSubpath()

            let rightGradient = Gradient(colors: [
                Color(hex: "8B6BFF"),
                Color(hex: "5B6CFF"),
                Color(hex: "19E6D1")
            ])
            context.fill(
                rightRibbon,
                with: .linearGradient(
                    rightGradient,
                    startPoint: CGPoint(x: 102 * scale, y: 20 * scale),
                    endPoint: CGPoint(x: 56 * scale, y: 100 * scale)
                )
            )

            // 4. Center Acoustic Diamond Core
            // M60 25 L70.5 44.5 L60 64 L49.5 44.5 L60 25 Z
            var diamond = Path()
            diamond.move(to: CGPoint(x: 60 * scale, y: 25 * scale))
            diamond.addLine(to: CGPoint(x: 70.5 * scale, y: 44.5 * scale))
            diamond.addLine(to: CGPoint(x: 60 * scale, y: 64 * scale))
            diamond.addLine(to: CGPoint(x: 49.5 * scale, y: 44.5 * scale))
            diamond.closeSubpath()

            let diamondGradient = Gradient(colors: [
                Color(hex: "7CFCEB"),
                Color(hex: "7C5CFF").opacity(0.88)
            ])
            context.fill(
                diamond,
                with: .linearGradient(
                    diamondGradient,
                    startPoint: CGPoint(x: 60 * scale, y: 22 * scale),
                    endPoint: CGPoint(x: 60 * scale, y: 76 * scale)
                )
            )

            // 5. Crisp Specular Highlight Edges
            var edge1 = Path()
            edge1.move(to: CGPoint(x: 26.5 * scale, y: 23.2 * scale))
            edge1.addLine(to: CGPoint(x: 42.2 * scale, y: 23.2 * scale))
            edge1.addCurve(
                to: CGPoint(x: 46.4 * scale, y: 25.8 * scale),
                control1: CGPoint(x: 44.0 * scale, y: 23.2 * scale),
                control2: CGPoint(x: 45.6 * scale, y: 24.2 * scale)
            )
            edge1.addLine(to: CGPoint(x: 65.2 * scale, y: 63 * scale))

            context.stroke(
                edge1,
                with: .color(Color.white.opacity(0.55)),
                lineWidth: 1.2 * scale
            )

            var edge2 = Path()
            edge2.move(to: CGPoint(x: 60 * scale, y: 26.8 * scale))
            edge2.addLine(to: CGPoint(x: 69 * scale, y: 44.5 * scale))
            edge2.addLine(to: CGPoint(x: 60 * scale, y: 62.2 * scale))

            context.stroke(
                edge2,
                with: .color(Color.white.opacity(0.65)),
                lineWidth: 1.1 * scale
            )
        }
        .frame(width: size, height: size)
    }
}

#Preview {
    ZStack {
        Color(hex: "05060A").ignoresSafeArea()
        VStack(spacing: 40) {
            VinxaLogoView(size: 108, glow: .intense)
            VinxaLogoView(size: 46, withTile: true)
        }
    }
}
