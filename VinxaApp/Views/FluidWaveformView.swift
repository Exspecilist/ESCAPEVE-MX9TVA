// FluidWaveformView.swift
// Recreates the fluid real-time audio waveform from the Figma design.
// Uses SwiftUI TimelineView + Canvas with harmonic sine ribbons and bell tapers.

import SwiftUI

struct FluidWaveformView: View {
    var active: Bool = true
    var height: CGFloat = 68
    var intensity: Double = 1.0

    var body: some View {
        TimelineView(.animation) { timeline in
            Canvas { context, size in
                let width = size.width
                let h = size.height
                let midY = h / 2.0

                let time = timeline.date.timeIntervalSinceReferenceDate
                let t = time

                // Simulated organic human speech envelope
                let syllable1 = sin(t * 3.9) * 0.5 + 0.5
                let syllable2 = sin(t * 7.3 + 1.1) * 0.5 + 0.5
                let phraseGate = max(0.22, sin(t * 1.35) * 0.48 + 0.58)
                let liveEnergy = active
                    ? (0.34 + 0.66 * (syllable1 * 0.6 + syllable2 * 0.4) * phraseGate) * intensity
                    : 0.12

                let phase = active ? (t * 2.8) : (t * 0.6)

                // 1. Baseline subtle glowing horizon thread
                var baseLine = Path()
                baseLine.move(to: CGPoint(x: 0, y: midY))
                baseLine.addLine(to: CGPoint(x: width, y: midY))

                let baseGrad = Gradient(stops: [
                    .init(color: VinxaTheme.teal.opacity(0.0), location: 0),
                    .init(color: VinxaTheme.teal.opacity(0.28), location: 0.2),
                    .init(color: VinxaTheme.sky.opacity(0.35), location: 0.5),
                    .init(color: VinxaTheme.violet.opacity(0.28), location: 0.8),
                    .init(color: VinxaTheme.violet.opacity(0.0), location: 1.0),
                ])
                context.stroke(
                    baseLine,
                    with: .linearGradient(
                        baseGrad,
                        startPoint: CGPoint(x: 0, y: midY),
                        endPoint: CGPoint(x: width, y: midY)
                    ),
                    lineWidth: 1
                )

                // 2. Harmonic Fluid Wave Ribbons
                struct RibbonConfig {
                    let amp: CGFloat
                    let freq: CGFloat
                    let speed: CGFloat
                    let offset: CGFloat
                    let lineWidth: CGFloat
                    let c1: Color
                    let c2: Color
                    let c3: Color
                    let fillAlpha: Double
                }

                let ribbons: [RibbonConfig] = [
                    RibbonConfig(
                        amp: h * 0.38,
                        freq: 0.026,
                        speed: 1.15,
                        offset: 0,
                        lineWidth: 2.2,
                        c1: VinxaTheme.teal,
                        c2: VinxaTheme.sky,
                        c3: VinxaTheme.violet,
                        fillAlpha: 0.15
                    ),
                    RibbonConfig(
                        amp: h * 0.29,
                        freq: 0.034,
                        speed: -0.92,
                        offset: 1.9,
                        lineWidth: 1.8,
                        c1: VinxaTheme.violet,
                        c2: Color(hex: "6366F1"),
                        c3: VinxaTheme.teal,
                        fillAlpha: 0.11
                    ),
                    RibbonConfig(
                        amp: h * 0.20,
                        freq: 0.045,
                        speed: 1.55,
                        offset: 3.6,
                        lineWidth: 1.2,
                        c1: Color(hex: "7CFCEB"),
                        c2: Color.white,
                        c3: Color(hex: "A78BFA"),
                        fillAlpha: 0.06
                    )
                ]

                for ribbon in ribbons {
                    let strokeGrad = Gradient(stops: [
                        .init(color: ribbon.c1.opacity(0), location: 0),
                        .init(color: ribbon.c1.opacity(0.9), location: 0.16),
                        .init(color: ribbon.c2.opacity(0.95), location: 0.5),
                        .init(color: ribbon.c3.opacity(0.9), location: 0.84),
                        .init(color: ribbon.c3.opacity(0), location: 1.0)
                    ])

                    let fillGrad = Gradient(stops: [
                        .init(color: ribbon.c1.opacity(0), location: 0),
                        .init(color: ribbon.c1.opacity(ribbon.fillAlpha), location: 0.22),
                        .init(color: ribbon.c2.opacity(ribbon.fillAlpha * 1.15), location: 0.5),
                        .init(color: ribbon.c3.opacity(ribbon.fillAlpha), location: 0.78),
                        .init(color: ribbon.c3.opacity(0), location: 1.0)
                    ])

                    var topPath = Path()
                    var closedPath = Path()

                    let step: CGFloat = 3.0
                    var firstPoint = true

                    for x in stride(from: 0, through: width, by: step) {
                        let norm = Double(x / width)
                        // Hanning-style bell taper
                        let bell = CGFloat(pow(sin(norm * Double.pi), 1.65))
                        let wave = sin(x * ribbon.freq + phase * ribbon.speed + ribbon.offset) * 0.68 +
                                   sin(x * ribbon.freq * 1.85 - phase * ribbon.speed * 0.7 + ribbon.offset) * 0.32
                        let y = midY + wave * ribbon.amp * bell * liveEnergy

                        if firstPoint {
                            topPath.move(to: CGPoint(x: x, y: y))
                            closedPath.move(to: CGPoint(x: x, y: y))
                            firstPoint = false
                        } else {
                            topPath.addLine(to: CGPoint(x: x, y: y))
                            closedPath.addLine(to: CGPoint(x: x, y: y))
                        }
                    }

                    // Return path for soft glowing ribbon body
                    for x in stride(from: width, through: 0, by: -step * 1.5) {
                        let norm = Double(x / width)
                        let bell = CGFloat(pow(sin(norm * Double.pi), 1.65))
                        let wave = sin(x * ribbon.freq + phase * ribbon.speed + ribbon.offset) * 0.68 +
                                   sin(x * ribbon.freq * 1.85 - phase * ribbon.speed * 0.7 + ribbon.offset) * 0.32
                        let y = midY - wave * ribbon.amp * 0.42 * bell * liveEnergy
                        closedPath.addLine(to: CGPoint(x: x, y: y))
                    }
                    closedPath.closeSubpath()

                    // Fill ribbon body
                    context.fill(
                        closedPath,
                        with: .linearGradient(
                            fillGrad,
                            startPoint: CGPoint(x: 0, y: midY),
                            endPoint: CGPoint(x: width, y: midY)
                        )
                    )

                    // Stroke crisp glowing ridge line
                    context.stroke(
                        topPath,
                        with: .linearGradient(
                            strokeGrad,
                            startPoint: CGPoint(x: 0, y: midY),
                            endPoint: CGPoint(x: width, y: midY)
                        ),
                        lineWidth: ribbon.lineWidth
                    )
                }
            }
        }
        .frame(height: height)
    }
}

#Preview {
    ZStack {
        Color(hex: "06070B").ignoresSafeArea()
        FluidWaveformView(active: true, height: 76)
            .padding(.horizontal, 16)
    }
}
