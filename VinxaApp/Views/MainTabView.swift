// MainTabView.swift
// Coastal Scrapbook floating tab bar separating Meetings, Ask Vinxa AI Assistant, and Settings.

import SwiftUI

struct MainTabView: View {
    @State private var selectedTab: Tab = .meetings
    @State private var downloadManager = ModelDownloadManager()

    enum Tab: Hashable {
        case meetings
        case assistant
        case settings

        var title: String {
            switch self {
            case .meetings: return "Meetings"
            case .assistant: return "Ask Vinxa"
            case .settings: return "Settings"
            }
        }

        var icon: String {
            switch self {
            case .meetings: return "waveform"
            case .assistant: return "sparkles"
            case .settings: return "gearshape"
            }
        }
    }

    var body: some View {
        ZStack {
            ScrapbookBackground(showsLocalBadge: true, ignoreTabEnvironment: true)

            VStack(spacing: 0) {
                TabView(selection: $selectedTab) {
                    HomeView(showsSettingsButton: false)
                        .tag(Tab.meetings)
                        .toolbar(.hidden, for: .tabBar)

                    VinxaAssistantView()
                        .tag(Tab.assistant)
                        .toolbar(.hidden, for: .tabBar)

                    SettingsView(downloadManager: downloadManager, isEmbeddedInTab: true)
                        .tag(Tab.settings)
                        .toolbar(.hidden, for: .tabBar)
                }
                .environment(\.isInsideMainTabView, true)
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                coastalTabBar
                    .padding(.horizontal, 28)
                    .padding(.top, 6)
                    .padding(.bottom, 6)
            }
        }
    }

    private var coastalTabBar: some View {
        HStack(spacing: 4) {
            ForEach([Tab.meetings, .assistant, .settings], id: \.self) { tab in
                let isSelected = selectedTab == tab
                Button {
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.8)) {
                        selectedTab = tab
                    }
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: tab.icon)
                            .font(.system(size: 18, weight: .semibold))
                        Text(tab.title)
                            .font(AppTheme.handFont(12.5))
                    }
                    .foregroundStyle(AppTheme.inkPrimary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background {
                        if isSelected {
                            Capsule()
                                .fill(AppTheme.seaGlass.opacity(0.82))
                                .overlay(
                                    Capsule()
                                        .stroke(AppTheme.inkPrimary, lineWidth: 1.4)
                                )
                        }
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(5)
        .inkCapsuleBorder(lineWidth: 1.6, fillColor: AppTheme.paperCard.opacity(0.95))
        .shadow(color: AppTheme.inkPrimary.opacity(0.14), radius: 6, x: 0, y: 3)
    }
}
