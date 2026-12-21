import SwiftUI

struct ProfileTabView: View {
    @ObservedObject var profileStore: PlayerProfileStore
    @ObservedObject var session: RoomSessionStore
    @ObservedObject var config: AppConfig
    @ObservedObject var themeStore: VPThemeStore

    @State private var showProfileSheet = false
    @State private var showServerSettings = false

    var body: some View {
        ZStack {
            VPBackground()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 22) {
                    headerBar
                    profileCard
                    appearanceCard
                    serverAndAboutCard
                }
                .padding(.horizontal, VPTheme.pagePadding)
                .padding(.top, 14)
                .padding(.bottom, 32)
            }
        }
        .sheet(isPresented: $showProfileSheet) {
            ProfileSetupSheet(profileStore: profileStore, isDismissable: true)
        }
        .sheet(isPresented: $showServerSettings) {
            ServerSettingsSheet(config: config, session: session)
        }
    }

    // MARK: - Header

    private var headerBar: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("PROFILE & SETTINGS")
                .font(VPTypography.caption(11, weight: .semibold))
                .tracking(3)
                .foregroundColor(VPTheme.goldPrimary)
            Text("我的")
                .font(VPTypography.display(34, weight: .bold))
                .foregroundColor(VPTheme.textPrimary)
        }
    }

    // MARK: - Player Identity Card

    private var profileCard: some View {
        VPLuxuryCard(padding: 20, highlightBorder: true) {
            HStack(spacing: 16) {
                VPAvatarView(
                    avatarId: profileStore.profile.avatarId,
                    size: 62,
                    showGoldRing: true
                )

                VStack(alignment: .leading, spacing: 5) {
                    Text(profileStore.profile.nickname.isEmpty ? "未命名玩家" : profileStore.profile.nickname)
                        .font(VPTypography.title(20))
                        .foregroundColor(VPTheme.textPrimary)
                        .lineLimit(1)

                    HStack(spacing: 6) {
                        Text(VPAvatarOption.option(for: profileStore.profile.avatarId).label)
                            .font(VPTypography.caption(11, weight: .semibold))
                            .foregroundColor(VPTheme.goldPrimary)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(VPTheme.bgElevated))

                        Text("ID \(profileStore.profile.id.prefix(6).uppercased())")
                            .font(VPTypography.code(11, weight: .regular))
                            .foregroundColor(VPTheme.textTertiary)
                    }
                }

                Spacer(minLength: 4)

                Button {
                    VPHaptics.light()
                    showProfileSheet = true
                } label: {
                    Text("编辑")
                        .font(VPTypography.caption(12, weight: .semibold))
                        .foregroundColor(VPTheme.goldPrimary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(
                            Capsule(style: .continuous)
                                .fill(VPTheme.bgElevated)
                        )
                        .overlay(
                            Capsule(style: .continuous)
                                .strokeBorder(VPTheme.goldHairline, lineWidth: 0.8)
                        )
                }
            }
        }
    }

    // MARK: - Appearance Mode Switcher

    private var appearanceCard: some View {
        VPLuxuryCard(padding: 18) {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("外观模式")
                            .font(VPTypography.title(17))
                            .foregroundColor(VPTheme.textPrimary)
                        Text("当前：\(themeStore.mode.subtitle)")
                            .font(VPTypography.caption(12))
                            .foregroundColor(VPTheme.textSecondary)
                    }
                    Spacer()
                    Image(systemName: themeStore.mode.symbolName)
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundColor(VPTheme.goldPrimary)
                }

                HStack(spacing: 12) {
                    appearanceOptionButton(for: .light)
                    appearanceOptionButton(for: .dark)
                }
            }
        }
    }

    private func appearanceOptionButton(for mode: VPAppearanceMode) -> some View {
        let isSelected = themeStore.mode == mode
        let previewBg = mode == .light ? Color(hex: 0xF6F3EC) : Color(hex: 0x0A0B0E)
        let previewCard = mode == .light ? Color(hex: 0xFFFFFF) : Color(hex: 0x171A22)
        let previewAccent = mode == .light ? Color(hex: 0xA97E34) : Color(hex: 0xD4AF6A)

        return Button {
            VPHaptics.selection()
            withAnimation(.easeInOut(duration: 0.22)) {
                themeStore.setMode(mode)
            }
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                // Mini theme swatch preview
                ZStack(alignment: .bottomLeading) {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(previewBg)
                        .frame(height: 54)
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(previewAccent.opacity(0.35), lineWidth: 0.8)
                        )

                    HStack(spacing: 6) {
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .fill(previewCard)
                            .frame(width: 34, height: 22)
                            .overlay(
                                RoundedRectangle(cornerRadius: 5, style: .continuous)
                                    .strokeBorder(previewAccent.opacity(0.28), lineWidth: 0.6)
                            )
                        VStack(alignment: .leading, spacing: 4) {
                            Capsule()
                                .fill(previewAccent)
                                .frame(width: 26, height: 4)
                            Capsule()
                                .fill(previewAccent.opacity(0.4))
                                .frame(width: 18, height: 4)
                        }
                    }
                    .padding(8)
                }

                HStack(spacing: 6) {
                    Image(systemName: mode.symbolName)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(isSelected ? VPTheme.goldPrimary : VPTheme.textSecondary)
                    Text(mode.title)
                        .font(VPTypography.headline(14, weight: .semibold))
                        .foregroundColor(VPTheme.textPrimary)
                    Spacer()
                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(isSelected ? VPTheme.goldPrimary : VPTheme.textTertiary)
                }
            }
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(isSelected ? VPTheme.goldPrimary.opacity(0.12) : VPTheme.bgElevated)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(
                        isSelected ? VPTheme.goldPrimary : VPTheme.goldHairline,
                        lineWidth: isSelected ? 1.4 : 0.8
                    )
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - Server & About Card

    private var serverAndAboutCard: some View {
        VPLuxuryCard(padding: 18) {
            VStack(spacing: 14) {
                Button {
                    VPHaptics.light()
                    showServerSettings = true
                } label: {
                    HStack(spacing: 12) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(VPTheme.bgElevated)
                                .frame(width: 36, height: 36)
                            Image(systemName: "server.rack")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundColor(VPTheme.goldPrimary)
                        }

                        VStack(alignment: .leading, spacing: 2) {
                            Text("服务端连接")
                                .font(VPTypography.headline(15, weight: .medium))
                                .foregroundColor(VPTheme.textPrimary)
                            Text("\(config.serverHost):\(config.serverPort)")
                                .font(VPTypography.code(11, weight: .regular))
                                .foregroundColor(VPTheme.textSecondary)
                        }

                        Spacer()

                        VPStatusPill(
                            text: serverStatusText,
                            dotColor: serverStatusColor,
                            textColor: VPTheme.textSecondary
                        )

                        Image(systemName: "chevron.right")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(VPTheme.textTertiary)
                    }
                }
                .buttonStyle(.plain)

                Divider().overlay(VPTheme.goldHairline)

                HStack {
                    Text("客户端版本")
                        .font(VPTypography.body(13))
                        .foregroundColor(VPTheme.textSecondary)
                    Spacer()
                    Text("iOS \(AppVersion.fullDisplay)")
                        .font(VPTypography.code(12, weight: .medium))
                        .foregroundColor(VPTheme.textPrimary)
                }

                HStack {
                    Text("服务端版本")
                        .font(VPTypography.body(13))
                        .foregroundColor(VPTheme.textSecondary)
                    Spacer()
                    Text(session.serverVersion.map { "v\($0)" } ?? "—")
                        .font(VPTypography.code(12, weight: .medium))
                        .foregroundColor(session.serverVersion != nil ? VPTheme.goldPrimary : VPTheme.textTertiary)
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
}
