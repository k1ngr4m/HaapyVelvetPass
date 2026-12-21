import SwiftUI

struct FoolKillerPlugin: GamePlugin {
    let id = "fool_killer"

    let descriptor = GameDescriptor(
        id: "fool_killer",
        name: "笨蛋杀手",
        englishName: "Fool Killer",
        tagline: "双盲接头 · 暗号暗杀 · 4–10 人爆笑聚会推理",
        minPlayers: 4,
        maxPlayers: 10,
        recommendedMin: 5,
        recommendedMax: 8,
        durationText: "10–20 分钟",
        symbolName: "theatermasks.fill",
        accentColor: Color(hex: 0xD46A5A),
        status: .playable,
        highlights: ["老板与杀手双盲暗号接头", "误杀老板好人立胜", "防偷窥掩护 + 语音上帝"]
    )

    @MainActor
    func makeLobbyConfigPreview() -> AnyView {
        AnyView(
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label("经典双盲接头规则", systemImage: "theatermasks.fill")
                        .font(VPTypography.caption(12, weight: .semibold))
                        .foregroundColor(Color(hex: 0xD46A5A))
                    Spacer()
                    Text("4–10 人 · 推荐 5–8 人")
                        .font(VPTypography.caption(11, weight: .medium))
                        .foregroundColor(VPTheme.textSecondary)
                }

                HStack(spacing: 8) {
                    campChip(
                        title: "红方 · 老板 & 杀手",
                        color: VPTheme.accentEvil,
                        desc: "互不相认，靠暗号接头并暗杀好人；误杀老板直接判负！"
                    )
                    campChip(
                        title: "蓝方 · 聚会好人",
                        color: VPTheme.accentGood,
                        desc: "观察异常举动与暗号破绽，投票放逐全部邪恶成员。"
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
    var minPlayerCount: Int = 4
    var onCommit: ((FoolKillerGameConfig) -> Void)? = nil

    private let mingleOptions = [30, 60, 90, 120]
    private let discussOptions = [60, 120, 180]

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

                // Player count selector (4..10)
                VStack(alignment: .leading, spacing: 8) {
                    Text("游戏人数（4–10 人）")
                        .font(VPTypography.caption(12, weight: .semibold))
                        .foregroundColor(VPTheme.textSecondary)

                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 7), spacing: 8) {
                        ForEach(4...10, id: \.self) { count in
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

                // Killer count selector
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("杀手数量（固定 1 名老板）")
                            .font(VPTypography.caption(12, weight: .semibold))
                            .foregroundColor(VPTheme.textSecondary)
                        Spacer()
                        if !config.allowsTwoKillers {
                            Text("8 人及以上可开启双杀手")
                                .font(VPTypography.caption(11))
                                .foregroundColor(VPTheme.textTertiary)
                        }
                    }

                    HStack(spacing: 10) {
                        killerPill(count: 1, title: "1 老板 + 1 杀手", enabled: true)
                        killerPill(count: 2, title: "1 老板 + 2 杀手", enabled: config.allowsTwoKillers)
                    }
                }

                // Mingle duration
                VStack(alignment: .leading, spacing: 8) {
                    Text("自由接头建议时长")
                        .font(VPTypography.caption(12, weight: .semibold))
                        .foregroundColor(VPTheme.textSecondary)

                    HStack(spacing: 8) {
                        ForEach(mingleOptions, id: \.self) { sec in
                            durationChip(label: "\(sec) 秒", selected: config.mingleSeconds == sec) {
                                config.mingleSeconds = sec
                                onCommit?(config)
                            }
                        }
                    }
                }

                // Discuss duration
                VStack(alignment: .leading, spacing: 8) {
                    Text("自由讨论建议时长")
                        .font(VPTypography.caption(12, weight: .semibold))
                        .foregroundColor(VPTheme.textSecondary)

                    HStack(spacing: 8) {
                        ForEach(discussOptions, id: \.self) { sec in
                            durationChip(label: "\(sec) 秒", selected: config.discussSeconds == sec) {
                                config.discussSeconds = sec
                                onCommit?(config)
                            }
                        }
                    }
                }
            }
        }
    }

    private func killerPill(count: Int, title: String, enabled: Bool) -> some View {
        let selected = config.killerCount == count
        return Button {
            guard enabled else { return }
            VPHaptics.light()
            config.killerCount = count
            onCommit?(config)
        } label: {
            Text(title)
                .font(VPTypography.caption(12, weight: .semibold))
                .foregroundColor(selected ? VPTheme.bgCanvas : (enabled ? VPTheme.textPrimary : VPTheme.textTertiary))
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
                .opacity(enabled ? 1 : 0.45)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
    }

    private func durationChip(label: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button {
            VPHaptics.light()
            action()
        } label: {
            Text(label)
                .font(VPTypography.caption(12, weight: .semibold))
                .foregroundColor(selected ? VPTheme.bgCanvas : VPTheme.textPrimary)
                .frame(maxWidth: .infinity)
                .frame(height: 34)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(selected ? VPTheme.goldGradient : LinearGradient(colors: [VPTheme.bgElevated, VPTheme.bgElevated], startPoint: .leading, endPoint: .trailing))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(selected ? Color.clear : VPTheme.goldHairline, lineWidth: 0.7)
                )
        }
        .buttonStyle(.plain)
    }
}
