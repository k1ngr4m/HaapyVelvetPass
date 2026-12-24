import SwiftUI

struct CreateRoomSheet: View {
    @ObservedObject var session: RoomSessionStore
    let profile: PlayerProfile
    let initialGameId: String

    @Environment(\.dismiss) private var dismiss
    @State private var selectedGameId: String
    @State private var avalonConfig: AvalonGameConfig = .recommended(for: 6)
    @State private var foolKillerConfig: FoolKillerGameConfig = .recommended(for: 6)
    @State private var isCreating: Bool = false

    init(session: RoomSessionStore, profile: PlayerProfile, initialGameId: String) {
        self.session = session
        self.profile = profile
        self.initialGameId = initialGameId
        _selectedGameId = State(initialValue: initialGameId)
    }

    private let registry = GameRegistry.shared

    private var selectedPlugin: GamePlugin? {
        registry.plugin(for: selectedGameId) ?? registry.allPlugins.first
    }

    private var canCreate: Bool {
        if selectedGameId == "avalon" {
            return avalonConfig.isValid
        }
        if selectedGameId == "fool_killer" {
            return foolKillerConfig.isValid
        }
        return true
    }

    private var createButtonTitle: String {
        if selectedGameId == "avalon" {
            if let msg = avalonConfig.validationMessage {
                return msg
            }
            return "立即开房（\(avalonConfig.playerCount) 人局）"
        }
        if selectedGameId == "fool_killer" {
            if let msg = foolKillerConfig.validationMessage {
                return msg
            }
            return "立即开房（\(foolKillerConfig.playerCount) 人局）"
        }
        return "立即开房"
    }

    var body: some View {
        ZStack {
            VPBackground()

            VStack(spacing: 0) {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("CREATE TABLE")
                            .font(VPTypography.caption(11, weight: .semibold))
                            .tracking(2)
                            .foregroundColor(VPTheme.goldPrimary)
                        Text("创建好友房间")
                            .font(VPTypography.title(24))
                            .foregroundColor(VPTheme.textPrimary)
                    }
                    Spacer()
                    Button { dismiss() } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(VPTheme.textSecondary)
                            .frame(width: 34, height: 34)
                            .background(Circle().fill(VPTheme.bgElevated))
                    }
                }
                .padding(.horizontal, VPTheme.pagePadding)
                .padding(.top, VPTheme.pagePadding)
                .padding(.bottom, 14)

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 18) {
                        // Game Selector
                        VStack(alignment: .leading, spacing: 10) {
                            Text("选择游戏")
                                .font(VPTypography.caption(12, weight: .semibold))
                                .foregroundColor(VPTheme.textSecondary)

                            ForEach(registry.allPlugins, id: \.id) { plugin in
                                let selected = plugin.id == selectedGameId
                                Button {
                                    VPHaptics.light()
                                    selectedGameId = plugin.id
                                } label: {
                                    VPLuxuryCard(padding: 16, highlightBorder: selected) {
                                        HStack(spacing: 12) {
                                            Image(systemName: plugin.descriptor.symbolName)
                                                .font(.system(size: 20, weight: .semibold))
                                                .foregroundColor(plugin.descriptor.accentColor)
                                                .frame(width: 40, height: 40)
                                                .background(RoundedRectangle(cornerRadius: 12).fill(plugin.descriptor.accentColor.opacity(0.14)))

                                            VStack(alignment: .leading, spacing: 3) {
                                                Text(plugin.descriptor.name)
                                                    .font(VPTypography.headline(16))
                                                    .foregroundColor(VPTheme.textPrimary)
                                                Text("\(plugin.descriptor.playerRangeText) · \(plugin.descriptor.recommendedRangeText)")
                                                    .font(VPTypography.caption(12))
                                                    .foregroundColor(VPTheme.textSecondary)
                                            }
                                            Spacer()
                                            Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                                                .foregroundColor(selected ? VPTheme.goldPrimary : VPTheme.textTertiary)
                                        }
                                    }
                                }
                                .buttonStyle(.plain)
                            }
                        }

                        if selectedGameId == "avalon" {
                            AvalonConfigEditorView(config: $avalonConfig, minPlayerCount: 5)
                        } else if selectedGameId == "fool_killer" {
                            FoolKillerConfigEditorView(config: $foolKillerConfig, minPlayerCount: 5)
                        } else if let plugin = selectedPlugin {
                            VPLuxuryCard(padding: 16) {
                                plugin.makeLobbyConfigPreview()
                            }
                        }
                    }
                    .padding(.horizontal, VPTheme.pagePadding)
                    .padding(.bottom, 20)
                }

                VStack(spacing: 8) {
                    if let error = session.toastError {
                        Text(error)
                            .font(VPTypography.caption(12, weight: .medium))
                            .foregroundColor(VPTheme.accentEvil)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }

                    VPPrimaryButton(
                        title: createButtonTitle,
                        systemImage: "sparkles",
                        isLoading: isCreating,
                        isDisabled: !canCreate
                    ) {
                        isCreating = true
                        Task {
                            let ok: Bool
                            if selectedGameId == "avalon" {
                                ok = await session.createAndJoinRoom(
                                    gameId: selectedGameId,
                                    profile: profile,
                                    maxPlayers: avalonConfig.playerCount,
                                    gameConfig: avalonConfig
                                )
                            } else if selectedGameId == "fool_killer" {
                                ok = await session.createAndJoinRoom(
                                    gameId: selectedGameId,
                                    profile: profile,
                                    maxPlayers: foolKillerConfig.playerCount,
                                    gameConfig: foolKillerConfig
                                )
                            } else {
                                ok = await session.createAndJoinRoom(gameId: selectedGameId, profile: profile)
                            }
                            isCreating = false
                            if ok { dismiss() }
                        }
                    }
                }
                .padding(.horizontal, VPTheme.pagePadding)
                .padding(.top, 12)
                .padding(.bottom, 16)
                .background(
                    VPTheme.bgCanvas.opacity(0.95)
                        .overlay(Divider().background(VPTheme.goldHairline), alignment: .top)
                )
            }
        }
        .onAppear {
            selectedGameId = initialGameId
        }
    }
}

// MARK: - Reusable Avalon Room Config Editor (Player Count + Role Counts + Lady of Lake)

struct AvalonConfigEditorView: View {
    @Binding var config: AvalonGameConfig
    var minPlayerCount: Int = 5
    var onCommit: ((AvalonGameConfig) -> Void)? = nil

    var body: some View {
        VPLuxuryCard(padding: 16) {
            VStack(alignment: .leading, spacing: 14) {
                // Header
                HStack {
                    Label("阿瓦隆房间配置", systemImage: "shield.lefthalf.filled")
                        .font(VPTypography.headline(14))
                        .foregroundColor(VPTheme.goldPrimary)
                    Spacer()
                    Button {
                        VPHaptics.light()
                        let next = AvalonGameConfig.recommended(for: max(config.playerCount, minPlayerCount))
                        config = next
                        onCommit?(next)
                    } label: {
                        Text("按人数推荐")
                            .font(VPTypography.caption(11, weight: .semibold))
                            .foregroundColor(VPTheme.goldLight)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(Capsule().fill(VPTheme.bgElevated))
                    }
                }

                // Player count selector (5-10)
                VStack(alignment: .leading, spacing: 8) {
                    let split = AvalonGameConfig.standardSplit(for: config.playerCount)
                    HStack {
                        Text("游戏人数")
                            .font(VPTypography.caption(12, weight: .semibold))
                            .foregroundColor(VPTheme.textSecondary)
                        Spacer()
                        Text("标准推荐 \(split.good) 蓝 · \(split.evil) 红")
                            .font(VPTypography.caption(11))
                            .foregroundColor(VPTheme.textTertiary)
                    }

                    HStack(spacing: 6) {
                        ForEach(5...10, id: \.self) { count in
                            let selected = config.playerCount == count
                            let disabled = count < minPlayerCount
                            Button {
                                guard !disabled else { return }
                                VPHaptics.light()
                                let next = AvalonGameConfig.recommended(for: count)
                                config = next
                                onCommit?(next)
                            } label: {
                                Text("\(count)人")
                                    .font(VPTypography.caption(12, weight: selected ? .bold : .medium))
                                    .foregroundColor(
                                        selected ? VPTheme.bgCanvas : (disabled ? VPTheme.textTertiary : VPTheme.textPrimary)
                                    )
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 34)
                                    .background(
                                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                                            .fill(selected ? AnyShapeStyle(VPTheme.goldGradient) : AnyShapeStyle(VPTheme.bgElevated))
                                    )
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                                            .strokeBorder(selected ? Color.clear : VPTheme.goldHairline, lineWidth: 0.7)
                                    )
                                    .opacity(disabled ? 0.45 : 1)
                            }
                            .buttonStyle(.plain)
                            .disabled(disabled)
                        }
                    }
                }

                // Live summary & validation pill
                HStack(spacing: 8) {
                    Text("已配 \(config.totalRoles) / \(config.playerCount) 人")
                        .font(VPTypography.caption(12, weight: .semibold))
                        .foregroundColor(config.isValid ? VPTheme.goldLight : VPTheme.accentEvil)

                    Text("·")
                        .foregroundColor(VPTheme.textTertiary)

                    Text("蓝方 \(config.goodCount)")
                        .font(VPTypography.caption(12, weight: .semibold))
                        .foregroundColor(VPTheme.accentGood)

                    Text("红方 \(config.evilCount)")
                        .font(VPTypography.caption(12, weight: .semibold))
                        .foregroundColor(VPTheme.accentEvil)

                    Spacer()

                    Text(config.isValid ? "配置就绪" : "人数不匹配")
                        .font(VPTypography.caption(10, weight: .semibold))
                        .foregroundColor(config.isValid ? VPTheme.accentEmerald : VPTheme.accentEvil)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(
                            Capsule().fill((config.isValid ? VPTheme.accentEmerald : VPTheme.accentEvil).opacity(0.16))
                        )
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(VPTheme.bgElevated))

                // Good Faction Roles
                VStack(alignment: .leading, spacing: 8) {
                    Text("蓝方阵营 · 亚瑟正义方")
                        .font(VPTypography.caption(11, weight: .semibold))
                        .foregroundColor(VPTheme.accentGood)

                    ForEach(AvalonRoleOption.goodRoles) { role in
                        roleStepperRow(role)
                    }
                }

                Divider().background(VPTheme.goldHairline)

                // Evil Faction Roles
                VStack(alignment: .leading, spacing: 8) {
                    Text("红方阵营 · 莫德雷德邪恶方")
                        .font(VPTypography.caption(11, weight: .semibold))
                        .foregroundColor(VPTheme.accentEvil)

                    ForEach(AvalonRoleOption.evilRoles) { role in
                        roleStepperRow(role)
                    }
                }

                Divider().background(VPTheme.goldHairline)

                // Lady of the Lake extension
                Toggle(isOn: Binding(
                    get: { config.ladyOfLake },
                    set: { newVal in
                        config.ladyOfLake = newVal
                        onCommit?(config)
                    }
                )) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("湖中仙女扩展")
                            .font(VPTypography.body(13, weight: .medium))
                            .foregroundColor(VPTheme.textPrimary)
                        Text("第 2/3/4 轮任务后私密查验阵营（7人+推荐）")
                            .font(VPTypography.caption(11))
                            .foregroundColor(VPTheme.textSecondary)
                    }
                }
                .tint(VPTheme.goldPrimary)
            }
        }
    }

    private func roleStepperRow(_ role: AvalonRoleOption) -> some View {
        let current = config.count(for: role.id)
        let maxAllowed = role.isUnique ? 1 : config.playerCount
        let accent = role.isEvil ? VPTheme.accentEvil : VPTheme.accentGood

        return HStack(spacing: 10) {
            Circle()
                .fill(current > 0 ? accent : VPTheme.textTertiary.opacity(0.35))
                .frame(width: 7, height: 7)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(role.name)
                        .font(VPTypography.body(13, weight: .semibold))
                        .foregroundColor(current > 0 ? VPTheme.textPrimary : VPTheme.textSecondary)
                    if current > 0 {
                        Text("已开启")
                            .font(VPTypography.caption(10, weight: .medium))
                            .foregroundColor(accent)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1)
                            .background(Capsule().fill(accent.opacity(0.14)))
                    }
                }
                Text(role.subtitle)
                    .font(VPTypography.caption(11))
                    .foregroundColor(VPTheme.textSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 6)

            HStack(spacing: 8) {
                Button {
                    VPHaptics.light()
                    config.setCount(current - 1, for: role.id)
                    onCommit?(config)
                } label: {
                    Image(systemName: "minus")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(current > 0 ? VPTheme.textPrimary : VPTheme.textTertiary)
                        .frame(width: 28, height: 28)
                        .background(Circle().fill(VPTheme.bgElevated))
                        .overlay(Circle().strokeBorder(VPTheme.goldHairline, lineWidth: 0.7))
                }
                .buttonStyle(.plain)
                .disabled(current <= 0)

                Text("\(current)")
                    .font(VPTypography.code(14, weight: .bold))
                    .foregroundColor(current > 0 ? VPTheme.goldLight : VPTheme.textTertiary)
                    .frame(minWidth: 20, alignment: .center)

                Button {
                    VPHaptics.light()
                    config.setCount(current + 1, for: role.id)
                    onCommit?(config)
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(current < maxAllowed ? VPTheme.bgCanvas : VPTheme.textTertiary)
                        .frame(width: 28, height: 28)
                        .background(
                            Circle().fill(
                                current < maxAllowed ? AnyShapeStyle(VPTheme.goldGradient) : AnyShapeStyle(VPTheme.bgElevated)
                            )
                        )
                }
                .buttonStyle(.plain)
                .disabled(current >= maxAllowed)
            }
        }
        .padding(.vertical, 4)
    }
}
