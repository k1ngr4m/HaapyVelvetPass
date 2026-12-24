import SwiftUI

struct FoolKillerPlugin: GamePlugin {
    let id = "fool_killer"

    let descriptor = GameDescriptor(
        id: "fool_killer",
        name: "笨蛋杀手",
        englishName: "Fool Killer",
        tagline: "双盲接头 · 4发子弹 · 3杀投票抓老板",
        minPlayers: 5,
        maxPlayers: 10,
        recommendedMin: 6,
        recommendedMax: 8,
        durationText: "10–20 分钟",
        symbolName: "theatermasks.fill",
        accentColor: Color(hex: 0xD46A5A),
        status: .playable,
        highlights: ["4发子弹 · 杀对3次进入投票", "杀错不死人 · 误杀老板直负", "防偷窥掩护 + 语音上帝"]
    )

    @MainActor
    func makeLobbyConfigPreview() -> AnyView {
        AnyView(
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label("双盲接头 · 4发子弹规则", systemImage: "theatermasks.fill")
                        .font(VPTypography.caption(12, weight: .semibold))
                        .foregroundColor(Color(hex: 0xD46A5A))
                    Spacer()
                    Text("5–10 人 · 固定 1 老板 1 杀手")
                        .font(VPTypography.caption(11, weight: .medium))
                        .foregroundColor(VPTheme.textSecondary)
                }

                HStack(spacing: 8) {
                    campChip(
                        title: "红方 · 老板 & 杀手",
                        color: VPTheme.accentEvil,
                        desc: "凭相同动作接头；共 4 发子弹，杀对 3 次进投票，误杀老板直接判负！"
                    )
                    campChip(
                        title: "蓝方 · 聚会好人",
                        color: VPTheme.accentGood,
                        desc: "被杀对将禁言禁投；存活玩家在终局投票中投出老板即获胜。"
                    )
                }
            }
        )
    }

    @MainActor
    func makeStageView(session: RoomSessionStore, profile: PlayerProfile) -> AnyView {
        AnyView(FoolKillerStageView(session: session, profile: profile))
    }

    private func campChip(title: String, color: Color, desc: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(VPTypography.caption(11, weight: .semibold))
                .foregroundColor(color)
            Text(desc)
                .font(VPTypography.caption(11, weight: .regular))
                .foregroundColor(VPTheme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(color.opacity(0.10))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(color.opacity(0.28), lineWidth: 0.7)
        )
    }
}

// MARK: - Fool Killer Config Editor View

struct FoolKillerConfigEditorView: View {
    @Binding var config: FoolKillerGameConfig
    var minPlayerCount: Int = 5
    var players: [RoomPlayer] = []
    var onCommit: ((FoolKillerGameConfig) -> Void)? = nil

    private var hasBots: Bool {
        players.contains(where: \.isBot)
    }

    private var sortedPlayers: [RoomPlayer] {
        players.sorted { $0.seat < $1.seat }
    }

    var body: some View {
        VPLuxuryCard(padding: 16) {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Label("笨蛋杀手房间配置", systemImage: "slider.horizontal.3")
                        .font(VPTypography.headline(15))
                        .foregroundColor(VPTheme.goldPrimary)
                    Spacer()
                    Text("\(config.goodCount) 好人 · \(config.evilCount) 邪恶")
                        .font(VPTypography.caption(12, weight: .semibold))
                        .foregroundColor(VPTheme.goldLight)
                }

                // Player count selector (5..10)
                VStack(alignment: .leading, spacing: 8) {
                    Text("游戏人数（5–10 人）")
                        .font(VPTypography.caption(12, weight: .semibold))
                        .foregroundColor(VPTheme.textSecondary)

                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 6), spacing: 8) {
                        ForEach(5...10, id: \.self) { count in
                            let disabled = count < minPlayerCount
                            let selected = config.playerCount == count
                            Button {
                                guard !disabled else { return }
                                VPHaptics.light()
                                config.adjust(forPlayerCount: count)
                                onCommit?(config)
                            } label: {
                                Text("\(count)")
                                    .font(VPTypography.code(14, weight: .bold))
                                    .foregroundColor(
                                        selected ? VPTheme.bgCanvas :
                                        disabled ? VPTheme.textTertiary : VPTheme.textPrimary
                                    )
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 36)
                                    .background(
                                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                                            .fill(selected ? VPTheme.goldGradient : LinearGradient(colors: [VPTheme.bgElevated, VPTheme.bgElevated], startPoint: .leading, endPoint: .trailing))
                                    )
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                                            .strokeBorder(selected ? Color.clear : VPTheme.goldHairline, lineWidth: 0.7)
                                    )
                                    .opacity(disabled ? 0.4 : 1)
                            }
                            .buttonStyle(.plain)
                            .disabled(disabled)
                        }
                    }
                }

                // Fixed rule summary
                VStack(alignment: .leading, spacing: 6) {
                    Text("固定编排与规则")
                        .font(VPTypography.caption(12, weight: .semibold))
                        .foregroundColor(VPTheme.textSecondary)

                    HStack(spacing: 8) {
                        ruleBadge("1 老板 + 1 杀手 + \(config.goodCount) 好人")
                        ruleBadge("共 \(config.totalBullets) 发子弹")
                        ruleBadge("杀对 \(config.targetKills) 次投票")
                    }
                }

                if hasBots {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("测试指定身份（含 AI 时生效）")
                            .font(VPTypography.caption(12, weight: .semibold))
                            .foregroundColor(VPTheme.goldPrimary)

                        debugRoleRow(
                            label: "老板",
                            selectedId: config.debugBossId,
                            accent: VPTheme.accentEvil
                        ) { targetId in
                            config.debugBossId = targetId
                            if let targetId, config.debugKillerId == targetId {
                                config.debugKillerId = nil
                            }
                            onCommit?(config)
                        }

                        debugRoleRow(
                            label: "杀手",
                            selectedId: config.debugKillerId,
                            accent: Color(hex: 0xD46A5A)
                        ) { targetId in
                            config.debugKillerId = targetId
                            if let targetId, config.debugBossId == targetId {
                                config.debugBossId = nil
                            }
                            onCommit?(config)
                        }
                    }
                }
            }
        }
    }

    private func debugRoleRow(
        label: String,
        selectedId: String?,
        accent: Color,
        onSelect: @escaping (String?) -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label)
                .font(VPTypography.caption(11, weight: .semibold))
                .foregroundColor(VPTheme.textSecondary)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    debugRoleChip(title: "随机", isSelected: selectedId == nil || !sortedPlayers.contains(where: { $0.id == selectedId }), accent: accent) {
                        onSelect(nil)
                    }
                    ForEach(sortedPlayers) { p in
                        debugRoleChip(
                            title: "\(p.seat)号 \(p.nickname)",
                            isSelected: selectedId == p.id,
                            accent: accent
                        ) {
                            onSelect(p.id)
                        }
                    }
                }
            }
        }
    }

    private func debugRoleChip(
        title: String,
        isSelected: Bool,
        accent: Color,
        action: @escaping () -> Void
    ) -> some View {
        Button {
            VPHaptics.light()
            action()
        } label: {
            Text(title)
                .font(VPTypography.caption(11, weight: isSelected ? .bold : .medium))
                .foregroundColor(isSelected ? VPTheme.onAccentText : VPTheme.textPrimary)
                .lineLimit(1)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(
                    Capsule().fill(isSelected ? accent : VPTheme.bgElevated)
                )
                .overlay(
                    Capsule().strokeBorder(isSelected ? accent : VPTheme.goldHairline, lineWidth: 0.7)
                )
        }
        .buttonStyle(.plain)
    }

    private func ruleBadge(_ text: String) -> some View {
        Text(text)
            .font(VPTypography.caption(11, weight: .semibold))
            .foregroundColor(VPTheme.goldLight)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(VPTheme.bgElevated)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(VPTheme.goldHairline, lineWidth: 0.7)
            )
    }
}
