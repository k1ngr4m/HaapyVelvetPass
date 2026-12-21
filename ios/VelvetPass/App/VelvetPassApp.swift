import SwiftUI

@main
struct VelvetPassApp: App {
    @StateObject private var config: AppConfig
    @StateObject private var profileStore: PlayerProfileStore
    @StateObject private var session: RoomSessionStore
    @StateObject private var themeStore: VPThemeStore

    init() {
        let cfg = AppConfig()
        _config = StateObject(wrappedValue: cfg)
        _profileStore = StateObject(wrappedValue: PlayerProfileStore())
        _session = StateObject(wrappedValue: RoomSessionStore(config: cfg))
        _themeStore = StateObject(wrappedValue: VPThemeStore())
    }

    var body: some Scene {
        WindowGroup {
            RootContainerView(
                config: config,
                profileStore: profileStore,
                session: session,
                themeStore: themeStore
            )
            .preferredColorScheme(themeStore.colorScheme)
        }
    }
}

struct RootContainerView: View {
    @ObservedObject var config: AppConfig
    @ObservedObject var profileStore: PlayerProfileStore
    @ObservedObject var session: RoomSessionStore
    @ObservedObject var themeStore: VPThemeStore

    @State private var showInitialSetup = false

    var body: some View {
        ZStack(alignment: .top) {
            Group {
                if let room = session.roomState {
                    if room.isPlaying, let plugin = GameRegistry.shared.plugin(for: room.gameId) {
                        plugin.makeStageView(session: session, profile: profileStore.profile)
                            .transition(.opacity.combined(with: .scale(scale: 0.98)))
                    } else {
                        RoomWaitingView(session: session, profile: profileStore.profile)
                            .transition(.opacity)
                    }
                } else {
                    MainTabView(
                        profileStore: profileStore,
                        session: session,
                        config: config,
                        themeStore: themeStore
                    )
                    .transition(.opacity)
                }
            }
            .animation(.spring(response: 0.4, dampingFraction: 0.85), value: session.roomState?.status)
            .animation(.spring(response: 0.4, dampingFraction: 0.85), value: session.roomState?.roomCode)

            // Global floating luxury toast for errors/notices
            if let error = session.toastError {
                HStack(spacing: 10) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundColor(VPTheme.goldPrimary)
                    Text(error)
                        .font(VPTypography.body(13, weight: .medium))
                        .foregroundColor(VPTheme.textPrimary)
                    Spacer(minLength: 4)
                    Button {
                        session.toastError = nil
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(VPTheme.textSecondary)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(VPTheme.bgElevated)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(VPTheme.accentEvil.opacity(0.55), lineWidth: 1)
                )
                .shadow(color: VPTheme.cardShadow, radius: 14, y: 6)
                .padding(.horizontal, 20)
                .padding(.top, 10)
                .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .onAppear {
            if !profileStore.profile.isConfigured {
                showInitialSetup = true
            }
        }
        .sheet(isPresented: $showInitialSetup) {
            ProfileSetupSheet(profileStore: profileStore, isDismissable: false)
                .interactiveDismissDisabled(true)
        }
    }
}
