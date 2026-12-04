// ScrapbookBackground.swift
// Aged parchment paper background with subtle palm-leaf shadows and Local Drive stamp.

import SwiftUI

private struct InsideMainTabViewKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    var isInsideMainTabView: Bool {
        get { self[InsideMainTabViewKey.self] }
        set { self[InsideMainTabViewKey.self] = newValue }
    }
}

struct ScrapbookBackground: View {
    var showsLocalBadge: Bool = true
    var ignoreTabEnvironment: Bool = false

    @Environment(\.isInsideMainTabView) private var isInsideMainTabView

    var body: some View {
        ZStack {
            AppTheme.paperBase
                .ignoresSafeArea()

            // Tiled aged parchment texture
            GeometryReader { geo in
                Image("bg_paper_texture")
                    .resizable(resizingMode: .tile)
                    .opacity(0.85)
                    .frame(width: geo.size.width, height: geo.size.height)
            }
            .ignoresSafeArea()

            // Subtle top-corner palm-leaf shadows
            palmLeafShadows
                .ignoresSafeArea()
                .allowsHitTesting(false)

            // Bottom-right Local Drive stamp (suppressed inside tab children so it stays at true screen bottom)
            if showsLocalBadge && (!isInsideMainTabView || ignoreTabEnvironment) {
                VStack {
                    Spacer()
                    HStack {
                        Spacer()
                        Image("badge_local_drive")
                            .resizable()
                            .scaledToFit()
                            .frame(width: 100)
                            .blendMode(.multiply)
                            .opacity(0.88)
                            .padding(.trailing, 10)
                            .padding(.bottom, 6)
                    }
                }
                .ignoresSafeArea(edges: .bottom)
                .allowsHitTesting(false)
            }
        }
    }

    private var palmLeafShadows: some View {
        ZStack {
            PalmShadowCluster(angle: 28, flipX: false)
                .frame(width: 240, height: 240)
                .position(x: 40, y: 70)

            PalmShadowCluster(angle: -32, flipX: true)
                .frame(width: 240, height: 240)
                .position(x: UIScreen.main.bounds.width - 30, y: 55)
        }
    }
}

private struct PalmShadowCluster: View {
    let angle: Double
    let flipX: Bool

    var body: some View {
        ZStack {
            ForEach(0..<6, id: \.self) { index in
                Capsule()
                    .fill(
                        LinearGradient(
                            colors: [
                                AppTheme.inkPrimary.opacity(0.11),
                                AppTheme.inkPrimary.opacity(0.03),
                                Color.clear
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .frame(width: 18, height: 170)
                    .rotationEffect(.degrees(Double(index - 2) * 14.0), anchor: .top)
            }
        }
        .scaleEffect(x: flipX ? -1 : 1, y: 1)
        .rotationEffect(.degrees(angle))
        .blur(radius: 7)
    }
}
