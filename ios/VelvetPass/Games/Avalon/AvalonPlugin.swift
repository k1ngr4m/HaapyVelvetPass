import SwiftUI

struct AvalonPlugin: GamePlugin {
    let id = "avalon"

    let descriptor = GameDescriptor(
        id: "avalon",
        name: "阿瓦隆",
        englishName: "The Resistance: Avalon",
        tagline: "暗夜推理 · 语音上帝主持 · 5–10 人经典阵营对抗",
        minPlayers: 5,
        maxPlayers: 10,
        recommendedMin: 6,
        recommendedMax: 8,
        durationText: "20–40 分钟",
        symbolName: "shield.lefthalf.filled",
        accentColor: VPTheme.goldPrimary,
        status: .playable,
        highlights: ["语音上帝自动主持", "服务端私有发牌", "支持 5–10 人与湖中仙女"]
    )

    @MainActor
    func makeLobbyConfigPreview() -> AnyView {
        AnyView(
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label("阵营配置建议", systemImage: "crown")
                        .font(VPTypography.caption(12, weight: .semibold))
                        .foregroundColor(VPTheme.goldPrimary)
                    Spacer()
                    Text("黄金人数 6–8 人 · 支持湖中仙女")
                        .font(VPTypography.caption(11, weight: .medium))
                        .foregroundColor(VPTheme.textSecondary)
                }

                HStack(spacing: 8) {
                    factionChip(title: "蓝方 · 亚瑟忠臣", color: VPTheme.accentGood, roles: "梅林 / 派西维尔 / 忠臣")
                    factionChip(title: "红方 · 莫德雷德", color: VPTheme.accentEvil, roles: "刺客 / 莫甘娜 / 莫德雷德 / 奥伯伦")
                }
            }
        )
    }

    @MainActor
    func makeStageView(session: RoomSessionStore, profile: PlayerProfile) -> AnyView {
        AnyView(AvalonStageView(session: session, profile: profile))
    }

    private func factionChip(title: String, color: Color, roles: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(VPTypography.caption(11, weight: .semibold))
                .foregroundColor(color)
            Text(roles)
                .font(VPTypography.caption(11, weight: .regular))
                .foregroundColor(VPTheme.textSecondary)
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
