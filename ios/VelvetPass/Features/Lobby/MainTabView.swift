import SwiftUI

enum VPMainTab: String, CaseIterable, Identifiable {
    case home
    case mine

    var id: String { rawValue }

    var title: String {
        switch self {
        case .home: return "首页"
        case .mine: return "我的"
        }
    }

    var icon: String {
        switch self {
        case .home: return "house"
        case .mine: return "person.crop.circle"
        }
    }

    var activeIcon: String {
        switch self {
        case .home: return "house.fill"
        case .mine: return "person.crop.circle.fill"
        }
    }
}

struct MainTabView: View {
    @ObservedObject var profileStore: PlayerProfileStore
    @ObservedObject var session: RoomSessionStore
    @ObservedObject var config: AppConfig
    @ObservedObject var themeStore: VPThemeStore

    @State private var selectedTab: VPMainTab = .home

    var body: some View {
        Group {
            switch selectedTab {
            case .home:
                LobbyView(profileStore: profileStore, session: session, config: config)
            case .mine:
                ProfileTabView(
                    profileStore: profileStore,
                    session: session,
                    config: config,
                    themeStore: themeStore
                )
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            bottomTabBar
        }
    }

    private var bottomTabBar: some View {
        VStack(spacing: 0) {
            Rectangle()
                .fill(VPTheme.goldHairline)
                .frame(height: 0.7)

            HStack(spacing: 8) {
                ForEach(VPMainTab.allCases) { tab in
                    let isActive = selectedTab == tab
                    Button {
                        guard selectedTab != tab else { return }
                        VPHaptics.selection()
                        withAnimation(.easeInOut(duration: 0.18)) {
                            selectedTab = tab
                        }
                    } label: {
                        VStack(spacing: 4) {
                            Image(systemName: isActive ? tab.activeIcon : tab.icon)
                                .font(.system(size: 20, weight: isActive ? .semibold : .regular))
                                .foregroundColor(isActive ? VPTheme.goldPrimary : VPTheme.textSecondary)

                            Text(tab.title)
                                .font(VPTypography.caption(11, weight: isActive ? .semibold : .medium))
                                .foregroundColor(isActive ? VPTheme.goldPrimary : VPTheme.textSecondary)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(
                            Capsule(style: .continuous)
                                .fill(isActive ? VPTheme.goldPrimary.opacity(0.12) : Color.clear)
                                .padding(.horizontal, 18)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 6)
            .padding(.bottom, 6)
        }
        .background(
            VPTheme.tabBarBackground
                .ignoresSafeArea(edges: .bottom)
        )
    }
}
