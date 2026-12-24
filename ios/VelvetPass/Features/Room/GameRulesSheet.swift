import SwiftUI

// MARK: - Game Rules Data Model

struct GameRuleRoleItem: Identifiable {
    let id = UUID()
    let name: String
    let factionLabel: String
    let isEvil: Bool
    let description: String
}

struct GameRuleQuestRow: Identifiable {
    let id = UUID()
    let playerCount: String
    let factionSplit: String
    let roundSizes: [String]
    let fourthNeedsTwoFails: Bool
}

struct GameRuleGuide {
    let gameId: String
    let title: String
    let englishTitle: String
    let metaSummary: String
    let overview: String
    let roles: [GameRuleRoleItem]
    let flowSteps: [String]
    let goodWinConditions: [String]
    let evilWinConditions: [String]
    let questTable: [GameRuleQuestRow]
    let tips: [String]

    static func guide(for gameId: String, fallbackName: String? = nil) -> GameRuleGuide {
        switch gameId {
        case "avalon":
            return avalon
        case "fool_killer":
            return foolKiller
        default:
            return GameRuleGuide(
                gameId: gameId,
                title: fallbackName ?? "游戏规则",
                englishTitle: "GAME RULES",
                metaSummary: "聚会桌游",
                overview: "请根据房间配置与页面提示完成每轮操作，注意保护自己的秘密身份。",
                roles: [],
                flowSteps: [
                    "房主确认人数与配置后点击开始游戏。",
                    "按照屏幕与语音提示查看身份并推进各阶段流程。",
                    "达成各自阵营的胜利条件即可赢得本局。"
                ],
                goodWinConditions: ["达成好人阵营的本局胜利目标。"],
                evilWinConditions: ["达成邪恶阵营的本局胜利目标。"],
                questTable: [],
                tips: ["线下游玩时请注意防偷窥，长按查看身份后及时松手隐藏。"]
            )
        }
    }

    static let avalon = GameRuleGuide(
        gameId: "avalon",
        title: "阿瓦隆",
        englishTitle: "THE RESISTANCE: AVALON",
        metaSummary: "5–10 人 · 推荐 6–8 人 · 20–40 分钟",
        overview: "阿瓦隆是一款经典阵营推理桌游。玩家秘密分为「蓝方·亚瑟忠臣」与「红方·莫德雷德」两大阵营，围绕 5 轮任务展开提名、投票与出征博弈。",
        roles: [
            GameRuleRoleItem(
                name: "梅林",
                factionLabel: "蓝方",
                isEvil: false,
                description: "夜晚能看到除莫德雷德外的所有红方玩家；必须隐藏好自己，避免终局被刺客刺杀。"
            ),
            GameRuleRoleItem(
                name: "派西维尔",
                factionLabel: "蓝方",
                isEvil: false,
                description: "夜晚能看到梅林与莫甘娜，但无法直接区分真假，需要通过发言辨认并掩护真梅林。"
            ),
            GameRuleRoleItem(
                name: "亚瑟忠臣",
                factionLabel: "蓝方",
                isEvil: false,
                description: "没有夜晚视野的普通好人，通过逻辑推理、发言与投票找出潜伏的叛徒。"
            ),
            GameRuleRoleItem(
                name: "刺客",
                factionLabel: "红方",
                isEvil: true,
                description: "即使蓝方先完成 3 次任务，刺客仍有最后一次机会指认并刺杀梅林，刺中即可逆转获胜。"
            ),
            GameRuleRoleItem(
                name: "莫甘娜",
                factionLabel: "红方",
                isEvil: true,
                description: "在派西维尔视野中伪装成梅林，制造真假梅林迷雾干扰好人判断。"
            ),
            GameRuleRoleItem(
                name: "莫德雷德",
                factionLabel: "红方",
                isEvil: true,
                description: "邪恶阵营首领，梅林在夜晚无法看到你的红方身份。"
            ),
            GameRuleRoleItem(
                name: "奥伯伦",
                factionLabel: "红方",
                isEvil: true,
                description: "独行坏人，不与红方队友互认，红方队友也不知道你是谁，但梅林能看到你。"
            ),
            GameRuleRoleItem(
                name: "莫德雷德爪牙",
                factionLabel: "红方",
                isEvil: true,
                description: "普通红方成员，夜晚与队友互认（不含奥伯伦），协助破坏任务。"
            )
        ],
        flowSteps: [
            "暗夜睁眼：语音上帝主持夜晚流程，玩家长按查看自己的秘密身份与夜晚视野。",
            "队长提名：当前队长根据本轮任务人数，挑选对应数量的队员组成出征小队。",
            "圆桌投票：全体玩家同时表决「赞成」或「反对」。赞成票过半则出征；否则否决计数 +1，队长顺延下一位。",
            "执行任务：出征队员秘密出牌。蓝方只能出「任务成功」，红方可选择「任务成功」或「任务失败」。",
            "任务结算与湖中仙女：只要出现规定数量的失败票（通常 1 票，7 人及以上第 4 轮需 2 票），该轮任务即失败。若开启湖中仙女，第 2/3/4 轮结束后持有者可私密查验 1 名玩家的阵营。",
            "终局刺杀：蓝方率先成功 3 轮时，若场上有刺客与梅林，进入刺杀阶段，刺客指认梅林定胜负。"
        ],
        goodWinConditions: [
            "率先成功完成 3 轮任务，且梅林在终局未被刺客成功刺杀。"
        ],
        evilWinConditions: [
            "累计破坏 3 轮任务（3 轮任务失败）。",
            "同一轮任务中连续 5 次组队投票未通过，圆桌陷入混乱红方直接获胜。",
            "蓝方完成 3 轮任务后，刺客在刺杀阶段成功指认出梅林。"
        ],
        questTable: [
            GameRuleQuestRow(playerCount: "5人", factionSplit: "3蓝 2红", roundSizes: ["2", "3", "2", "3", "3"], fourthNeedsTwoFails: false),
            GameRuleQuestRow(playerCount: "6人", factionSplit: "4蓝 2红", roundSizes: ["2", "3", "4", "3", "4"], fourthNeedsTwoFails: false),
            GameRuleQuestRow(playerCount: "7人", factionSplit: "4蓝 3红", roundSizes: ["2", "3", "3", "4*", "4"], fourthNeedsTwoFails: true),
            GameRuleQuestRow(playerCount: "8人", factionSplit: "5蓝 3红", roundSizes: ["3", "4", "4", "5*", "5"], fourthNeedsTwoFails: true),
            GameRuleQuestRow(playerCount: "9人", factionSplit: "6蓝 3红", roundSizes: ["3", "4", "4", "5*", "5"], fourthNeedsTwoFails: true),
            GameRuleQuestRow(playerCount: "10人", factionSplit: "6蓝 4红", roundSizes: ["3", "4", "4", "5*", "5"], fourthNeedsTwoFails: true)
        ],
        tips: [
            "标有「*」的第 4 轮任务（7–10 人局）需要至少 2 张失败票才会判定任务失败。",
            "湖中仙女查验后会移交给被查验者，且无法重复查验曾持有过湖中仙女的玩家。",
            "任意时刻可点击顶部「我的身份」或「对局记录」回看信息。"
        ]
    )

    static let foolKiller = GameRuleGuide(
        gameId: "fool_killer",
        title: "笨蛋杀手",
        englishTitle: "FOOL KILLER",
        metaSummary: "5–10 人 · 推荐 6–8 人 · 10–20 分钟",
        overview: "笨蛋杀手是一款线下氛围感拉满的双盲接头暗杀桌游。固定 1 名老板 + 1 名杀手对抗其余好人：老板和杀手开局互不知晓身份，只能靠相同的秘密接头动作暗中相认，并配合完成指定次数的精准击杀（5 人局 3 发子弹 2 杀，6–10 人局 4 发子弹 3 杀）。",
        roles: [
            GameRuleRoleItem(
                name: "老板",
                factionLabel: "邪恶阵营",
                isEvil: true,
                description: "开局知晓接头动作与首个目标；每次开枪后天黑由你从存活好人中指定下一目标。既要暗中把目标暗示给杀手，又要躲避杀手误杀，且在终局投票中不能被好人投出。"
            ),
            GameRuleRoleItem(
                name: "杀手",
                factionLabel: "邪恶阵营",
                isEvil: true,
                description: "开局只知晓接头动作，不知道谁是老板也不知道目标是谁。需在交流中通过接头动作认出老板、读懂暗示并开枪击杀目标。5 人局 3 发子弹杀对 2 次、6–10 人局 4 发子弹杀对 3 次进入终局投票。"
            ),
            GameRuleRoleItem(
                name: "好人",
                factionLabel: "好人阵营",
                isEvil: false,
                description: "普通聚会宾客，观察场上异常动作、眼神交流与谁在悄悄指人。若被杀对则出局并禁言禁投；存活到最终投票并投出老板即可获胜。"
            )
        ],
        flowSteps: [
            "秘密发牌：全员查看身份卡（带 5 秒防偷窥锁定）。老板与杀手获得相同的秘密接头动作，老板额外获知第 1 轮击杀目标。",
            "自由接头与暗杀：天亮自由聊天互动。老板通过接头动作与隐晦暗示向杀手传递目标；杀手确认后在手机上选择目标开枪（其余玩家屏幕带有掩护操作防止暴露）。",
            "开枪结算：命中老板指定目标则该好人出局且本局禁言禁投；杀错好人则浪费 1 发子弹但无人出局；若误杀老板则直接结束，好人获胜！",
            "天黑换目标：未达目标击杀数且剩余子弹仍足够时，全员闭眼，老板睁眼在手机上指定下一轮击杀目标，随后天亮继续。",
            "最终投票抓老板：杀手完成目标击杀次数后进入终局投票，所有存活玩家讨论并投票指认老板（不可投给自己，已出局玩家不可发言、不可投票）。"
        ],
        goodWinConditions: [
            "杀手在任意轮次误杀了老板（惊天乌龙，好人直接获胜）。",
            "杀手剩余子弹已不足以完成目标击杀次数（含子弹打光），好人提前获胜。",
            "进入最终投票后，存活玩家成功将最高票投给老板（不能平票）。"
        ],
        evilWinConditions: [
            "杀手在限定子弹内成功完成目标次数击杀，且在最终投票中老板未被投出（投错人或平票均判坏人获胜）。"
        ],
        questTable: [],
        tips: [
            "固定编排：1 老板 + 1 杀手 + 其余好人；5 人局 3 发子弹杀对 2 次进投票，6–10 人局 4 发子弹杀对 3 次进投票。",
            "好人被暗杀出局后请严格遵守「禁言且不可提示」规则，保持终局悬念。",
            "任务阶段好人与老板也可在页面使用「记录怀疑对象」作为掩护，避免只有杀手低头操作手机暴露身份。"
        ]
    )
}

// MARK: - Room Bottom Entry Card

struct GameRulesEntryCard: View {
    let gameId: String
    var gameName: String? = nil
    let onTap: () -> Void

    private var displayName: String {
        if let gameName, !gameName.isEmpty {
            return gameName
        }
        return GameRuleGuide.guide(for: gameId).title
    }

    var body: some View {
        Button {
            VPHaptics.light()
            onTap()
        } label: {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(VPTheme.goldPrimary.opacity(0.14))
                        .frame(width: 40, height: 40)
                    Image(systemName: "book.closed.fill")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(VPTheme.goldPrimary)
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text("查看《\(displayName)》游戏规则")
                        .font(VPTypography.headline(14, weight: .semibold))
                        .foregroundColor(VPTheme.textPrimary)
                    Text("阵营职责 · 流程说明 · 胜负条件")
                        .font(VPTypography.caption(11))
                        .foregroundColor(VPTheme.textSecondary)
                }

                Spacer(minLength: 8)

                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(VPTheme.goldPrimary)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(VPTheme.cardSurfaceGradient)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(VPTheme.goldHairline, lineWidth: 0.9)
            )
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Game Rules Sheet

struct GameRulesSheet: View {
    let gameId: String
    var gameName: String? = nil
    @Environment(\.dismiss) private var dismiss

    private var guide: GameRuleGuide {
        GameRuleGuide.guide(for: gameId, fallbackName: gameName)
    }

    var body: some View {
        ZStack {
            VPBackground()

            VStack(spacing: 0) {
                header
                    .padding(.horizontal, VPTheme.pagePadding)
                    .padding(.top, 20)
                    .padding(.bottom, 14)

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 14) {
                        overviewCard

                        if !guide.roles.isEmpty {
                            rolesCard
                        }

                        flowCard
                        winConditionsCard

                        if !guide.questTable.isEmpty {
                            questTableCard
                        }

                        if !guide.tips.isEmpty {
                            tipsCard
                        }
                    }
                    .padding(.horizontal, VPTheme.pagePadding)
                    .padding(.bottom, 32)
                }
            }
        }
    }

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 4) {
                Text("GAME RULES · 游戏规则")
                    .font(VPTypography.caption(10, weight: .semibold))
                    .tracking(1.8)
                    .foregroundColor(VPTheme.goldPrimary)
                Text(guide.title)
                    .font(VPTypography.title(24))
                    .foregroundColor(VPTheme.textPrimary)
                Text(guide.metaSummary)
                    .font(VPTypography.caption(12, weight: .medium))
                    .foregroundColor(VPTheme.textSecondary)
            }
            Spacer()
            Button {
                VPHaptics.light()
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(VPTheme.textSecondary)
                    .frame(width: 34, height: 34)
                    .background(Circle().fill(VPTheme.bgElevated))
            }
        }
    }

    private var overviewCard: some View {
        VPLuxuryCard(padding: 16, highlightBorder: true) {
            VStack(alignment: .leading, spacing: 8) {
                Label("玩法简介", systemImage: "sparkles")
                    .font(VPTypography.headline(14))
                    .foregroundColor(VPTheme.goldPrimary)
                Text(guide.overview)
                    .font(VPTypography.body(13))
                    .foregroundColor(VPTheme.textPrimary)
                    .lineSpacing(4)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var rolesCard: some View {
        VPLuxuryCard(padding: 16) {
            VStack(alignment: .leading, spacing: 12) {
                Label("阵营与角色", systemImage: "person.2.fill")
                    .font(VPTypography.headline(14))
                    .foregroundColor(VPTheme.goldPrimary)

                VStack(spacing: 10) {
                    ForEach(guide.roles) { role in
                        let accent = role.isEvil ? VPTheme.accentEvil : VPTheme.accentGood
                        VStack(alignment: .leading, spacing: 5) {
                            HStack(spacing: 8) {
                                Text(role.name)
                                    .font(VPTypography.body(14, weight: .semibold))
                                    .foregroundColor(VPTheme.textPrimary)
                                Text(role.factionLabel)
                                    .font(VPTypography.caption(10, weight: .semibold))
                                    .foregroundColor(accent)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2)
                                    .background(Capsule().fill(accent.opacity(0.16)))
                                Spacer()
                            }
                            Text(role.description)
                                .font(VPTypography.caption(12))
                                .foregroundColor(VPTheme.textSecondary)
                                .lineSpacing(3)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(11)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(VPTheme.bgElevated)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(accent.opacity(0.28), lineWidth: 0.7)
                        )
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var flowCard: some View {
        VPLuxuryCard(padding: 16) {
            VStack(alignment: .leading, spacing: 12) {
                Label("对局流程", systemImage: "list.number")
                    .font(VPTypography.headline(14))
                    .foregroundColor(VPTheme.goldPrimary)

                VStack(alignment: .leading, spacing: 10) {
                    ForEach(Array(guide.flowSteps.enumerated()), id: \.offset) { idx, step in
                        HStack(alignment: .top, spacing: 10) {
                            Text("\(idx + 1)")
                                .font(VPTypography.code(11, weight: .bold))
                                .foregroundColor(VPTheme.bgCanvas)
                                .frame(width: 20, height: 20)
                                .background(Circle().fill(VPTheme.goldPrimary))
                                .padding(.top, 1)

                            Text(step)
                                .font(VPTypography.body(13))
                                .foregroundColor(VPTheme.textSecondary)
                                .lineSpacing(3)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var winConditionsCard: some View {
        VPLuxuryCard(padding: 16) {
            VStack(alignment: .leading, spacing: 12) {
                Label("胜负条件", systemImage: "crown.fill")
                    .font(VPTypography.headline(14))
                    .foregroundColor(VPTheme.goldPrimary)

                factionWinBlock(
                    title: "好人 / 蓝方获胜",
                    color: VPTheme.accentGood,
                    items: guide.goodWinConditions
                )

                factionWinBlock(
                    title: "邪恶 / 红方获胜",
                    color: VPTheme.accentEvil,
                    items: guide.evilWinConditions
                )
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func factionWinBlock(title: String, color: Color, items: [String]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(VPTypography.caption(12, weight: .semibold))
                .foregroundColor(color)
            ForEach(items, id: \.self) { item in
                HStack(alignment: .top, spacing: 6) {
                    Text("•")
                        .foregroundColor(color)
                    Text(item)
                        .font(VPTypography.caption(12))
                        .foregroundColor(VPTheme.textSecondary)
                        .lineSpacing(3)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(color.opacity(0.10))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(color.opacity(0.28), lineWidth: 0.7)
        )
    }

    private var questTableCard: some View {
        VPLuxuryCard(padding: 16) {
            VStack(alignment: .leading, spacing: 10) {
                Label("5–10 人各轮任务人数", systemImage: "tablecells")
                    .font(VPTypography.headline(14))
                    .foregroundColor(VPTheme.goldPrimary)

                HStack {
                    Text("人数")
                        .frame(width: 40, alignment: .leading)
                    Text("阵营")
                        .frame(width: 58, alignment: .leading)
                    ForEach(1...5, id: \.self) { r in
                        Text("R\(r)")
                            .frame(maxWidth: .infinity)
                    }
                }
                .font(VPTypography.caption(11, weight: .semibold))
                .foregroundColor(VPTheme.goldLight)
                .padding(.vertical, 6)
                .padding(.horizontal, 8)
                .background(RoundedRectangle(cornerRadius: 8).fill(VPTheme.bgElevated))

                ForEach(guide.questTable) { row in
                    HStack {
                        Text(row.playerCount)
                            .font(VPTypography.caption(12, weight: .semibold))
                            .foregroundColor(VPTheme.textPrimary)
                            .frame(width: 40, alignment: .leading)
                        Text(row.factionSplit)
                            .font(VPTypography.caption(11))
                            .foregroundColor(VPTheme.textSecondary)
                            .frame(width: 58, alignment: .leading)
                        ForEach(Array(row.roundSizes.enumerated()), id: \.offset) { idx, val in
                            let isTwoFail = idx == 3 && row.fourthNeedsTwoFails
                            Text(val)
                                .font(VPTypography.code(12, weight: isTwoFail ? .bold : .medium))
                                .foregroundColor(isTwoFail ? VPTheme.accentEvil : VPTheme.textPrimary)
                                .frame(maxWidth: .infinity)
                        }
                    }
                    .padding(.vertical, 4)
                    .padding(.horizontal, 8)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var tipsCard: some View {
        VPLuxuryCard(padding: 16) {
            VStack(alignment: .leading, spacing: 8) {
                Label("规则提示", systemImage: "lightbulb.fill")
                    .font(VPTypography.headline(14))
                    .foregroundColor(VPTheme.goldPrimary)
                ForEach(guide.tips, id: \.self) { tip in
                    HStack(alignment: .top, spacing: 6) {
                        Text("•")
                            .foregroundColor(VPTheme.goldPrimary)
                        Text(tip)
                            .font(VPTypography.caption(12))
                            .foregroundColor(VPTheme.textSecondary)
                            .lineSpacing(3)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
