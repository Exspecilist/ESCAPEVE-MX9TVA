// SketchShapes.swift
// Torn-paper button style and organic hand-drawn charcoal ink border modifiers.

import SwiftUI

// MARK: - Torn Paper Shape

struct TornPaperShape: Shape {
    var seed: Int = 1
    var jagHeight: CGFloat = 2.6
    var stepWidth: CGFloat = 7.0

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let w = rect.width
        let h = rect.height
        guard w > 0, h > 0 else { return path }

        func noise(_ i: Int, _ salt: Int) -> CGFloat {
            let x = sin(Double(i * 127 + salt * 311 + seed * 73)) * 43758.5453
            return CGFloat(x - floor(x))
        }

        let topSteps = max(4, Int(w / stepWidth))
        let sideSteps = max(3, Int(h / stepWidth))

        path.move(to: CGPoint(x: 2, y: jagHeight * noise(0, 1)))

        // Top edge
        for i in 1...topSteps {
            let x = w * CGFloat(i) / CGFloat(topSteps)
            let y = jagHeight * (noise(i, 1) - 0.3)
            path.addLine(to: CGPoint(x: x, y: y))
        }

        // Right edge
        for i in 1...sideSteps {
            let y = h * CGFloat(i) / CGFloat(sideSteps)
            let x = w - jagHeight * (noise(i, 2) - 0.3)
            path.addLine(to: CGPoint(x: x, y: y))
        }

        // Bottom edge
        for i in stride(from: topSteps - 1, through: 0, by: -1) {
            let x = w * CGFloat(i) / CGFloat(topSteps)
            let y = h - jagHeight * (noise(i, 3) - 0.3)
            path.addLine(to: CGPoint(x: x, y: y))
        }

        // Left edge
        for i in stride(from: sideSteps - 1, through: 1, by: -1) {
            let y = h * CGFloat(i) / CGFloat(sideSteps)
            let x = jagHeight * (noise(i, 4) - 0.3)
            path.addLine(to: CGPoint(x: x, y: y))
        }

        path.closeSubpath()
        return path
    }
}

// MARK: - Torn Paper Button Style

struct TornPaperButtonStyle: ButtonStyle {
    var stripColor: Color
    var foregroundColor: Color = AppTheme.inkPrimary
    var seed: Int = 7
    var height: CGFloat = 54

    func makeBody(configuration: Configuration) -> some View {
        ZStack {
            // Outer white/cream torn-paper backing with drop shadow
            TornPaperShape(seed: seed, jagHeight: 2.8, stepWidth: 7.5)
                .fill(Color(hex: "FBF8F1"))
                .shadow(color: AppTheme.inkPrimary.opacity(0.18), radius: 3, x: 0, y: 2)

            // Inner colored strip with hand-drawn charcoal outline
            configuration.label
                .foregroundStyle(foregroundColor)
                .frame(maxWidth: .infinity)
                .frame(height: height - 10)
                .background(
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(stripColor)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .stroke(AppTheme.inkPrimary.opacity(0.85), lineWidth: 1.5)
                )
                .padding(.horizontal, 7)
                .padding(.vertical, 5)
        }
        .frame(height: height)
        .scaleEffect(configuration.isPressed ? 0.97 : 1.0)
        .animation(.spring(response: 0.22, dampingFraction: 0.72), value: configuration.isPressed)
    }
}

// MARK: - Organic Ink Border Modifier

struct InkBorderModifier: ViewModifier {
    var cornerRadius: CGFloat = 14
    var lineWidth: CGFloat = 1.6
    var fillColor: Color? = AppTheme.paperCard.opacity(0.82)
    var isCapsule: Bool = false

    func body(content: Content) -> some View {
        content
            .background {
                if let fillColor {
                    if isCapsule {
                        Capsule()
                            .fill(fillColor)
                            .shadow(color: AppTheme.inkPrimary.opacity(0.08), radius: 2, x: 0, y: 1.5)
                    } else {
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .fill(fillColor)
                            .shadow(color: AppTheme.inkPrimary.opacity(0.08), radius: 2, x: 0, y: 1.5)
                    }
                }
            }
            .overlay {
                if isCapsule {
                    ZStack {
                        Capsule()
                            .stroke(AppTheme.inkPrimary.opacity(0.85), lineWidth: lineWidth)
                        Capsule()
                            .stroke(AppTheme.inkPrimary.opacity(0.25), lineWidth: 0.8)
                            .offset(x: 0.6, y: 0.6)
                    }
                } else {
                    ZStack {
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .stroke(AppTheme.inkPrimary.opacity(0.85), lineWidth: lineWidth)
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .stroke(AppTheme.inkPrimary.opacity(0.25), lineWidth: 0.8)
                            .offset(x: 0.7, y: 0.7)
                    }
                }
            }
            .clipShape(
                isCapsule
                    ? AnyShape(Capsule())
                    : AnyShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            )
    }
}

extension View {
    func inkBorder(
        cornerRadius: CGFloat = 14,
        lineWidth: CGFloat = 1.6,
        fillColor: Color? = AppTheme.paperCard.opacity(0.82)
    ) -> some View {
        modifier(
            InkBorderModifier(
                cornerRadius: cornerRadius,
                lineWidth: lineWidth,
                fillColor: fillColor,
                isCapsule: false
            )
        )
    }

    func inkCapsuleBorder(
        lineWidth: CGFloat = 1.5,
        fillColor: Color? = AppTheme.paperCard.opacity(0.85)
    ) -> some View {
        modifier(
            InkBorderModifier(
                cornerRadius: 999,
                lineWidth: lineWidth,
                fillColor: fillColor,
                isCapsule: true
            )
        )
    }
}
