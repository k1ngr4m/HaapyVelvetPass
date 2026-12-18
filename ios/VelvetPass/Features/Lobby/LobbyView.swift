import SwiftUI

struct LobbyView: View {
    @ObservedObject var profileStore: PlayerProfileStore
    @ObservedObject var session: RoomSessionStore
    @ObservedObject var config: AppConfig

    @State private var showProfileSheet = false
    @State private var showCreateRoomSheet = false
    @State private var showJoinRoomSheet = false
    @State private var showServerSettings = false
    @State private var preselectedGameId: String = "avalon"

    private let registry = GameRegistry.shared

    var body: some View {
        ZStack {
            VPBackground()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 24) {
                    headerBar
                    heroActionSection
                    gamesCollectionSection
                    versionFooter
                }
                .padding(.horizontal, VPTheme.pagePadding)
                .padding(.top, 14)
                .padding(.bottom, 36)
            }
        }
        .task {
            await session.refreshServerHealth()
        }
        .sheet(isPresented: $showProfileSheet) {
            ProfileSetupSheet(profileStore: profileStore, isDismissable: true)
        }
        .sheet(isPresented: $showCreateRoomSheet) {
            CreateRoomSheet(
                session: session,
                profile: profileStore.profile,
                initialGameId: preselectedGameId
            )
        }
        .sheet(isPresented: $showJoinRoomSheet) {
            JoinRoomSheet(session: session, profile: profileStore.profile)
        }
        .sheet(isPresented: $showServerSettings) {
            ServerSettingsSheet(config: config, session: session)
        }
    }

    // MARK: - Top Brand Header

    private var headerBar: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 3) {
                Text("VELVETPASS")
                    .font(VPTypography.caption(11, weight: .semibold))
                    .tracking(3)
                    .foregroundColor(VPTheme.goldPrimary)
                Text("过牌")
                    .font(VPTypography.display(34, weight: .bold))
                    .foregroundColor(VPTheme.textPrimary)
            }

            Spacer()

            HStack(spacing: 10) {
                Button {
                    VPHaptics.light()
                    showServerSettings = true
                } label: {
                    VPStatusPill(
                        text: serverStatusText,
                        dotColor: serverStatusColor,
                        textColor: VPTheme.textSecondary
                    )
                }

                Button {
                    VPHaptics.light()
                    showProfileSheet = true
                } label: {
                    VPAvatarView(avatarId: profileStore.profile.avatarId, size: 42, showGoldRing: true)
                }
            }
        }
    }

    private var serverStatusText: String {
        guard let online = session.serverOnline else { return "连接中" }
        return online ? "在线" : "离线"
    }

    private var serverStatusColor: Color {
        guard let online = session.serverOnline else { return VPTheme.goldPrimary }
        return online ? VPTheme.accentEmerald : VPTheme.accentEvil
    }

    // MARK: - Hero Create / Join Actions

    private var heroActionSection: some View {
        VPLuxuryCard(padding: 20, highlightBorder: true) {
            VStack(alignment: .leading, spacing: 18) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("好友聚会 · 无需真人上帝")
                            .font(VPTypography.caption(12, weight: .semibold))
                            .foregroundColor(VPTheme.goldPrimary)
                        Text("开一局暗夜桌游")
                            .font(VPTypography.title(22))
                            .foregroundColor(VPTheme.textPrimary)
                        Text("每人持自己手机进房，线上线下同桌畅玩")
                            .font(VPTypography.body(13))
                            .foregroundColor(VPTheme.textSecondary)
                    }
                    Spacer()
                    Image(systemName: "sparkles")
                        .font(.system(size: 22))
                        .foregroundStyle(VPTheme.goldGradient)
                }

                HStack(spacing: 12) {
                    VPPrimaryButton(title: "创建房间", systemImage: "plus.circle.fill") {
                        preselectedGameId = "avalon"
                        showCreateRoomSheet = true
                    }

                    VPSecondaryButton(title: "加入房间", systemImage: "qrcode.viewfinder") {
                        showJoinRoomSheet = true
                    }
                }
            }
        }
    }

    // MARK: - Pluggable Game Catalog

    private var gamesCollectionSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text("聚会游戏馆")
                    .font(VPTypography.title(20))
                    .foregroundColor(VPTheme.textPrimary)
                Spacer()
                Text("模块化持续扩展")
                    .font(VPTypography.caption(12))
                    .foregroundColor(VPTheme.textSecondary)
            }

            VStack(spacing: 14) {
                ForEach(registry.allDescriptors) { game in
                    gameCard(game)
                }
            }
        }
    }

    private func gameCard(_ game: GameDescriptor) -> some View {
        let isAvailable = game.status != .comingSoon
        return Button {
            guard isAvailable else {
                VPHaptics.light()
                return
            }
            VPHaptics.medium()
            preselectedGameId = game.id
            showCreateRoomSheet = true
        } label: {
            VPLuxuryCard(padding: 18, highlightBorder: game.id == "avalon") {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(alignment: .top, spacing: 14) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(game.accentColor.opacity(0.14))
                                .frame(width: 52, height: 52)
                            Image(systemName: game.symbolName)
                                .font(.system(size: 23, weight: .semibold))
                                .foregroundColor(game.accentColor)
                        }
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .strokeBorder(game.accentColor.opacity(0.32), lineWidth: 0.8)
                        )

                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 8) {
                                Text(game.name)
                                    .font(VPTypography.title(19))
                                    .foregroundColor(VPTheme.textPrimary)
                                Text(game.status.badgeText)
                                    .font(VPTypography.caption(10, weight: .semibold))
                                    .foregroundColor(game.status == .comingSoon ? VPTheme.textSecondary : VPTheme.bgCanvas)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(
                                        Capsule().fill(
                                            game.status == .comingSoon ? VPTheme.bgElevated : game.status.badgeColor
                                        )
                                    )
                            }

                            Text(game.englishName)
                                .font(VPTypography.caption(11, weight: .medium))
                                .tracking(0.8)
                                .foregroundColor(VPTheme.textTertiary)
                        }

                        Spacer()

                        if isAvailable {
                            Image(systemName: "chevron.right")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundColor(VPTheme.goldPrimary)
                                .padding(.top, 4)
                        }
                    }

                    Text(game.tagline)
                        .font(VPTypography.body(14))
                        .foregroundColor(VPTheme.textSecondary)
                        .multilineTextAlignment(.leading)

                    HStack(spacing: 12) {
                        metaBadge(icon: "person.2.fill", text: "\(game.playerRangeText) · \(game.recommendedRangeText)")
                        metaBadge(icon: "clock", text: game.durationText)
                    }
                }
            }
            .opacity(isAvailable ? 1.0 : 0.68)
        }
        .buttonStyle(.plain)
    }

    private func metaBadge(icon: String, text: String) -> some View {
        HStack(spacing: 5) {
            Image(systemName: icon)
                .font(.system(size: 11))
                .foregroundColor(VPTheme.goldPrimary)
            Text(text)
                .font(VPTypography.caption(11, weight: .medium))
                .foregroundColor(VPTheme.textSecondary)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background(
            Capsule().fill(VPTheme.bgElevated)
        )
    }

    private var versionFooter: some View {
        HStack(spacing: 6) {
            Spacer()
            Text("VelvetPass iOS \(AppVersion.fullDisplay)")
                .font(VPTypography.code(11, weight: .regular))
                .foregroundColor(VPTheme.textTertiary)
            if let serverVer = session.serverVersion {
                Text("· Server v\(serverVer)")
                    .font(VPTypography.code(11, weight: .regular))
                    .foregroundColor(VPTheme.textTertiary)
            }
            Spacer()
        }
        .padding(.top, 4)
    }
}
