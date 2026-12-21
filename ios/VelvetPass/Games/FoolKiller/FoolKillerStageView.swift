import SwiftUI
import Combine

struct FoolKillerStageView: View {
    @ObservedObject var session: RoomSessionStore
    let profile: PlayerProfile

    @StateObject private var voiceGod = AvalonVoiceGod()
    @State private var revealSecretCard = false
    @State private var showIdentitySheet = false
    @State private var showHistorySheet = false
    @State private var selectedKillTargetId: String? = nil
    @State private var selectedVoteTargetId: String? = nil
    @State private var localSuspectId: String? = nil // Local-only note for civilians to prevent shoulder-surfing
    @State private var nowMs: Int64 = Int64(Date().timeIntervalSince1970 * 1000)

    private let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    private var state: FoolKillerGameState? {
        guard let data = session.rawGameState else { return nil }
        return try? JSONDecoder().decode(FoolKillerGameState.self, from: data)
    }

    private var isHost: Bool {
        session.isHost(profileId: profile.id)
    }

    private func meStatus(_ state: FoolKillerGameState) -> FoolKillerPlayerStatus? {
        state.player(by: profile.id)
    }

    private var phaseAccentColor: Color {
        switch state?.phase {
        case "assassination": return VPTheme.accentEvil
        case "mingle": return Color(hex: 0xD46A5A)
        case "game_over":
            return state?.winner == "good" ? VPTheme.accentGood : VPTheme.accentEvil
        default: return VPTheme.goldPrimary
        }
    }

    var body: some View {
        ZStack {
            VPBackground(accentGlow: phaseAccentColor)

            if let state {
                VStack(spacing: 0) {
                    topBar(state)
                        .padding(.horizontal, VPTheme.pagePadding)
                        .padding(.top, 8)
                        .padding(.bottom, 10)

                    ScrollView(showsIndicators: false) {
                        VStack(spacing: 16) {
                            roundStatusHeader(state)
                            voiceGodBanner(state)
                            phaseContent(state)
                        }
                        .padding(.horizontal, VPTheme.pagePadding)
                        .padding(.bottom, 32)
                    }
                }
                .onAppear {
                    voiceGod.handleCue(state.voiceCue)
                }
                .onChange(of: state.voiceCue.id) { _ in
                    voiceGod.handleCue(state.voiceCue)
                }
                .onChange(of: state.phase) { _ in
                    selectedKillTargetId = nil
                    selectedVoteTargetId = nil
                }
                .onReceive(timer) { date in
                    nowMs = Int64(date.timeIntervalSince1970 * 1000)
                }
                .onDisappear {
                    voiceGod.stopSpeaking()
                }
                .sheet(isPresented: $showIdentitySheet) {
                    identitySheet(state)
                }
                .sheet(isPresented: $showHistorySheet) {
                    historySheet(state)
                }
            } else {
                VStack(spacing: 14) {
                    ProgressView().tint(VPTheme.goldPrimary)
                    Text("正在发牌与生成秘密暗号...")
                        .font(VPTypography.body(14))
                        .foregroundColor(VPTheme.textSecondary)
                }
            }
        }
    }

    // MARK: - Top Bar

    private func topBar(_ state: FoolKillerGameState) -> some View {
        HStack(spacing: 8) {
            Button {
                VPHaptics.light()
                showIdentitySheet = true
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "eye.fill")
                        .font(.system(size: 12, weight: .semibold))
                    Text("身份/暗号")
                        .font(VPTypography.caption(12, weight: .semibold))
                }
                .foregroundColor(VPTheme.goldLight)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(Capsule().fill(VPTheme.bgElevated))
                .overlay(Capsule().strokeBorder(VPTheme.goldHairline, lineWidth: 0.8))
            }

            Button {
                VPHaptics.light()
                showHistorySheet = true
            } label: {
                Image(systemName: "clock.arrow.circlepath")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(VPTheme.textSecondary)
                    .frame(width: 34, height: 34)
                    .background(Circle().fill(VPTheme.bgElevated))
            }

            Spacer()

            Button {
                VPHaptics.light()
                voiceGod.isMuted.toggle()
            } label: {
                Image(systemName: voiceGod.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(voiceGod.isMuted ? VPTheme.textTertiary : VPTheme.goldPrimary)
                    .frame(width: 34, height: 34)
                    .background(Circle().fill(VPTheme.bgElevated))
            }

            Button {
                VPHaptics.light()
                session.leaveRoom()
            } label: {
                Image(systemName: "rectangle.portrait.and.arrow.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(VPTheme.textSecondary)
                    .frame(width: 34, height: 34)
                    .background(Circle().fill(VPTheme.bgElevated))
            }
        }
    }

    // MARK: - Header & Voice Banner

    private func roundStatusHeader(_ state: FoolKillerGameState) -> some View {
        VPLuxuryCard(padding: 14, highlightBorder: true) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("FOOL KILLER · 第 \(state.currentRound) 轮")
                        .font(VPTypography.caption(10, weight: .semibold))
                        .tracking(1.6)
                        .foregroundColor(VPTheme.goldPrimary)
                    Text(phaseTitle(state.phase))
                        .font(VPTypography.headline(17))
                        .foregroundColor(VPTheme.textPrimary)
                }

                Spacer()

                VStack(alignment: .trailing, spacing: 4) {
                    Text("存活 \(state.aliveCount) / \(state.players.count)")
                        .font(VPTypography.code(13, weight: .bold))
                        .foregroundColor(VPTheme.goldLight)
                    if let countdown = remainingSeconds(for: state) {
                        Text(countdown > 0 ? "建议剩余 \(countdown)s" : "建议时长已到")
                            .font(VPTypography.caption(11, weight: .semibold))
                            .foregroundColor(countdown > 0 ? VPTheme.textSecondary : VPTheme.accentEvil)
                    } else if let me = meStatus(state), !me.alive {
                        Text("你已出局 · 观战中")
                            .font(VPTypography.caption(11, weight: .semibold))
                            .foregroundColor(VPTheme.accentEvil)
                    }
                }
            }
        }
    }

    private func voiceGodBanner(_ state: FoolKillerGameState) -> some View {
        HStack(spacing: 10) {
            Image(systemName: voiceGod.isSpeaking ? "waveform" : "sparkles")
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(VPTheme.goldPrimary)
            Text(voiceGod.currentLine.isEmpty ? state.voiceCue.text : voiceGod.currentLine)
                .font(VPTypography.caption(12, weight: .medium))
                .foregroundColor(VPTheme.textSecondary)
                .lineLimit(3)
            Spacer(minLength: 4)
            Button {
                VPHaptics.light()
                voiceGod.replay(state.voiceCue.sequence ?? [state.voiceCue.text])
            } label: {
                Image(systemName: "arrow.counterclockwise")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(VPTheme.goldPrimary)
                    .padding(6)
                    .background(Circle().fill(VPTheme.bgElevated))
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(VPTheme.bgSurface.opacity(0.9)))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(VPTheme.goldHairline, lineWidth: 0.7))
    }

    private func phaseTitle(_ phase: String) -> String {
        switch phase {
        case "briefing": return "秘密看牌与暗号下发"
        case "mingle": return "自由互动与暗号接头"
        case "assassination": return "秘密暗杀行动"
        case "night_result": return "案情公布"
        case "discussion": return "自由讨论盘逻辑"
        case "voting": return "放逐投票"
        case "vote_result": return "投票结果揭晓"
        case "game_over": return "终局复盘"
        default: return phase
        }
    }

    private func remainingSeconds(for state: FoolKillerGameState) -> Int? {
        let total: Int
        switch state.phase {
        case "mingle": total = state.config.mingleSeconds
        case "discussion": total = state.config.discussSeconds
        default: return nil
        }
        let elapsed = max(0, Int((nowMs - state.phaseStartedAt) / 1000))
        return max(0, total - elapsed)
    }

    // MARK: - Phase Dispatcher

    @ViewBuilder
    private func phaseContent(_ state: FoolKillerGameState) -> some View {
        switch state.phase {
        case "briefing":
            briefingView(state)
        case "mingle":
            mingleView(state)
        case "assassination":
            assassinationView(state)
        case "night_result":
            nightResultView(state)
        case "discussion":
            discussionView(state)
        case "voting":
            votingView(state)
        case "vote_result":
            voteResultView(state)
        case "game_over":
            gameOverView(state)
        default:
            EmptyView()
        }
    }

    // MARK: - 1. Briefing Phase

    private func briefingView(_ state: FoolKillerGameState) -> some View {
        let ready = state.briefingReadyIds.contains(profile.id)
        return VStack(spacing: 16) {
            secretIdentityCard(state, alwaysVisible: revealSecretCard, toggleable: true)

            VPLuxuryCard(padding: 14) {
                HStack {
                    Text("已确认身份人数")
                        .font(VPTypography.caption(13, weight: .medium))
                        .foregroundColor(VPTheme.textSecondary)
                    Spacer()
                    Text("\(state.briefingReadyIds.count) / \(state.players.count)")
                        .font(VPTypography.code(14, weight: .bold))
                        .foregroundColor(VPTheme.goldPrimary)
                }
            }

            if !ready {
                VPPrimaryButton(title: "我已记牢身份", systemImage: "checkmark.shield.fill") {
                    VPHaptics.success()
                    session.sendGameAction("briefing.confirm")
                }
            } else {
                VPSecondaryButton(title: "已确认 · 等待其他玩家", systemImage: "clock", tint: VPTheme.accentEmerald) {}
                    .disabled(true)
            }

            if isHost {
                VPSecondaryButton(title: "房主立即开启第 1 轮互动", systemImage: "forward.fill") {
                    VPHaptics.medium()
                    session.sendGameAction("briefing.finish")
                }
            }
        }
    }

    // MARK: - 2. Mingle Phase

    private func mingleView(_ state: FoolKillerGameState) -> some View {
        let meAlive = meStatus(state)?.alive ?? false
        let priv = state.myPrivate
        let aliveOthers = state.players.filter { $0.alive && $0.id != profile.id }

        return VStack(spacing: 16) {
            // Compact secret status banner (tap to peek full card)
            VPLuxuryCard(padding: 14) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(priv.role.isEvil ? "秘密接头状态" : "观察提示")
                            .font(VPTypography.headline(14))
                            .foregroundColor(priv.role.isEvil ? Color(hex: 0xD46A5A) : VPTheme.accentGood)
                        Spacer()
                        Button {
                            VPHaptics.light()
                            showIdentitySheet = true
                        } label: {
                            Text("偷看暗号/身份")
                                .font(VPTypography.caption(11, weight: .semibold))
                                .foregroundColor(VPTheme.goldPrimary)
                        }
                    }

                    if priv.role.isEvil {
                        if priv.linked, let partners = priv.linkedPartnerIds, !partners.isEmpty {
                            let names = partners.map { state.playerLabel(by: $0) }.joined(separator: "、")
                            HStack(spacing: 6) {
                                Image(systemName: "checkmark.seal.fill")
                                    .foregroundColor(VPTheme.goldPrimary)
                                Text("接头成功！已确认队友：\(names)")
                                    .font(VPTypography.caption(12, weight: .semibold))
                                    .foregroundColor(VPTheme.goldLight)
                            }
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(RoundedRectangle(cornerRadius: 10).fill(VPTheme.goldPrimary.opacity(0.14)))
                        } else {
                            Text("尚未成功认亲：请在线下/语音中自然使出暗号，并在下方选择你怀疑的队友进行双盲接头。")
                                .font(VPTypography.caption(12))
                                .foregroundColor(VPTheme.textSecondary)
                        }

                        if priv.role.isKiller, priv.linked, let marked = priv.bossMarkedTargetId, !marked.isEmpty {
                            HStack(spacing: 6) {
                                Image(systemName: "scope")
                                    .foregroundColor(VPTheme.accentEvil)
                                Text("老板悬赏目标：\(state.playerLabel(by: marked))")
                                    .font(VPTypography.caption(12, weight: .bold))
                                    .foregroundColor(VPTheme.accentEvil)
                            }
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(RoundedRectangle(cornerRadius: 10).fill(VPTheme.accentEvil.opacity(0.14)))
                        }
                    } else {
                        Text("留意大家的异常手势、多余台词与眼神交流！下方可随时记录怀疑对象（仅自己可见，同时掩护手机操作）。")
                            .font(VPTypography.caption(12))
                            .foregroundColor(VPTheme.textSecondary)
                    }
                }
            }

            if meAlive {
                if priv.role.isBoss || priv.role.isKiller {
                    // Double-blind link selector
                    VPLuxuryCard(padding: 14) {
                        VStack(alignment: .leading, spacing: 10) {
                            Text(priv.role.isBoss ? "秘密接头：选择你认为的杀手" : "秘密接头：选择你认为的老板")
                                .font(VPTypography.headline(14))
                                .foregroundColor(VPTheme.textPrimary)
                            Text("双向选对即可立刻认亲，可随时更改")
                                .font(VPTypography.caption(11))
                                .foregroundColor(VPTheme.textSecondary)

                            playerSelectGrid(
                                players: aliveOthers,
                                selectedId: priv.myLinkGuess,
                                accent: VPTheme.goldPrimary
                            ) { target in
                                VPHaptics.light()
                                session.sendGameAction("mingle.link", data: ["targetId": target.id])
                            }
                        }
                    }

                    // Boss bounty marker
                    if priv.role.isBoss {
                        VPLuxuryCard(padding: 14) {
                            VStack(alignment: .leading, spacing: 10) {
                                Text("老板悬赏：秘密指定本轮暗杀目标")
                                    .font(VPTypography.headline(14))
                                    .foregroundColor(VPTheme.accentEvil)
                                Text("仅已接头成功的杀手能看到你的准星标记")
                                    .font(VPTypography.caption(11))
                                    .foregroundColor(VPTheme.textSecondary)

                                playerSelectGrid(
                                    players: aliveOthers,
                                    selectedId: priv.bossMarkedTargetId,
                                    accent: VPTheme.accentEvil
                                ) { target in
                                    VPHaptics.light()
                                    let nextId = (priv.bossMarkedTargetId == target.id) ? "" : target.id
                                    session.sendGameAction("mingle.mark_target", data: ["targetId": nextId])
                                }
                            }
                        }
                    }
                } else {
                    // Civilian anti-exposure local suspect note
                    VPLuxuryCard(padding: 14) {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("侦探笔记：标记最可疑的玩家")
                                .font(VPTypography.headline(14))
                                .foregroundColor(VPTheme.textPrimary)
                            Text("仅本地记录，方便推理且防止通过操作手机暴露身份")
                                .font(VPTypography.caption(11))
                                .foregroundColor(VPTheme.textSecondary)

                            playerSelectGrid(
                                players: aliveOthers,
                                selectedId: localSuspectId,
                                accent: VPTheme.accentGood
                            ) { target in
                                VPHaptics.light()
                                localSuspectId = (localSuspectId == target.id) ? nil : target.id
                            }
                        }
                    }
                }
            }

            if isHost {
                VPPrimaryButton(title: "结束互动 · 进入秘密暗杀", systemImage: "moon.fill") {
                    VPHaptics.medium()
                    session.sendGameAction("mingle.finish")
                }
            } else {
                Text("等待房主结束自由互动阶段...")
                    .font(VPTypography.caption(12))
                    .foregroundColor(VPTheme.textTertiary)
            }
        }
    }

    // MARK: - 3. Assassination Phase

    private func assassinationView(_ state: FoolKillerGameState) -> some View {
        let meAlive = meStatus(state)?.alive ?? false
        let priv = state.myPrivate
        let aliveOthers = state.players.filter { $0.alive && $0.id != profile.id }

        return VStack(spacing: 16) {
            VPLuxuryCard(padding: 14) {
                HStack {
                    Text("已完成秘密操作人数")
                        .font(VPTypography.caption(13))
                        .foregroundColor(VPTheme.textSecondary)
                    Spacer()
                    Text("\(state.nightSubmittedIds.count) / \(state.aliveCount)")
                        .font(VPTypography.code(14, weight: .bold))
                        .foregroundColor(VPTheme.accentEvil)
                }
            }

            if !meAlive {
                VPLuxuryCard(padding: 16) {
                    Text("你已出局，请保持安静观看本轮暗杀结果。")
                        .font(VPTypography.body(14))
                        .foregroundColor(VPTheme.textSecondary)
                }
            } else if priv.hasSubmitted {
                VPLuxuryCard(padding: 18, highlightBorder: true) {
                    VStack(spacing: 8) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 28))
                            .foregroundColor(VPTheme.accentEmerald)
                        Text("操作已锁定，请保持自然等待他人完成...")
                            .font(VPTypography.headline(15))
                            .foregroundColor(VPTheme.textPrimary)
                    }
                    .frame(maxWidth: .infinity)
                }
            } else if priv.role.isKiller {
                VPLuxuryCard(padding: 16, highlightBorder: true) {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("选择你的暗杀目标")
                            .font(VPTypography.headline(16))
                            .foregroundColor(VPTheme.accentEvil)

                        if priv.linked, let marked = priv.bossMarkedTargetId, !marked.isEmpty {
                            Text("老板悬赏目标：\(state.playerLabel(by: marked))（已标红框提示）")
                                .font(VPTypography.caption(12, weight: .semibold))
                                .foregroundColor(VPTheme.goldLight)
                        } else {
                            Text("警告：你尚未与老板认亲！盲杀若误中老板，好人将直接获胜！")
                                .font(VPTypography.caption(12, weight: .semibold))
                                .foregroundColor(VPTheme.accentEvil)
                        }

                        playerSelectGrid(
                            players: aliveOthers,
                            selectedId: selectedKillTargetId,
                            accent: VPTheme.accentEvil,
                            highlightBadgeId: priv.linked ? priv.bossMarkedTargetId : nil,
                            highlightBadgeText: "老板悬赏"
                        ) { target in
                            VPHaptics.light()
                            selectedKillTargetId = target.id
                        }

                        VPPrimaryButton(
                            title: selectedKillTargetId == nil ? "请先选择暗杀目标" : "确认暗杀 \(state.playerLabel(by: selectedKillTargetId!))",
                            systemImage: "bolt.fill",
                            isDisabled: selectedKillTargetId == nil
                        ) {
                            guard let tid = selectedKillTargetId else { return }
                            VPHaptics.medium()
                            session.sendGameAction("assassination.act", data: ["targetId": tid])
                        }

                        VPSecondaryButton(title: "太危险了，本轮选择空刀（放弃）", systemImage: "hand.raised.fill", tint: VPTheme.textSecondary) {
                            VPHaptics.light()
                            session.sendGameAction("assassination.act", data: ["targetId": ""])
                        }
                    }
                }
            } else {
                // Boss & Civilian cover screen to avoid exposing who is Killer
                VPLuxuryCard(padding: 18) {
                    VStack(spacing: 14) {
                        Image(systemName: "shield.lefthalf.filled")
                            .font(.system(size: 30))
                            .foregroundColor(VPTheme.goldPrimary)
                        Text("暗杀进行中 · 掩护确认")
                            .font(VPTypography.headline(16))
                            .foregroundColor(VPTheme.textPrimary)
                        Text("为了防止线下通过点击手机暴露杀手身份，请点击下方按钮完成掩护操作。")
                            .font(VPTypography.caption(12))
                            .foregroundColor(VPTheme.textSecondary)
                            .multilineTextAlignment(.center)

                        VPPrimaryButton(title: "完成掩护确认", systemImage: "checkmark.circle.fill") {
                            VPHaptics.medium()
                            session.sendGameAction("assassination.cover")
                        }
                    }
                }
            }

            if isHost {
                VPSecondaryButton(title: "房主强制结算本轮暗杀", systemImage: "bolt.shield", tint: VPTheme.textSecondary) {
                    VPHaptics.warning()
                    session.sendGameAction("assassination.force_resolve")
                }
            }
        }
    }

    // MARK: - 4. Night Result Phase

    private func nightResultView(_ state: FoolKillerGameState) -> some View {
        let outcome = state.lastNightOutcome
        return VStack(spacing: 16) {
            VPLuxuryCard(padding: 20, highlightBorder: true) {
                VStack(spacing: 12) {
                    Image(systemName: (outcome?.eliminatedIds.isEmpty ?? true) ? "moon.stars.fill" : "exclamationmark.triangle.fill")
                        .font(.system(size: 36))
                        .foregroundColor((outcome?.eliminatedIds.isEmpty ?? true) ? VPTheme.accentEmerald : VPTheme.accentEvil)

                    Text(outcome?.summary ?? "天亮了")
                        .font(VPTypography.headline(17))
                        .foregroundColor(VPTheme.textPrimary)
                        .multilineTextAlignment(.center)

                    Text("出局玩家真实身份将在终局时统一揭晓。")
                        .font(VPTypography.caption(12))
                        .foregroundColor(VPTheme.textSecondary)
                }
                .frame(maxWidth: .infinity)
            }

            rosterOverviewCard(state)

            if isHost {
                VPPrimaryButton(title: "进入自由讨论", systemImage: "bubble.left.and.bubble.right.fill") {
                    VPHaptics.medium()
                    session.sendGameAction("result.continue")
                }
            } else {
                Text("等待房主开启自由讨论...")
                    .font(VPTypography.caption(12))
                    .foregroundColor(VPTheme.textTertiary)
            }
        }
    }

    // MARK: - 5. Discussion Phase

    private func discussionView(_ state: FoolKillerGameState) -> some View {
        VStack(spacing: 16) {
            VPLuxuryCard(padding: 16) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("线下 / 语音自由盘逻辑")
                        .font(VPTypography.headline(16))
                        .foregroundColor(VPTheme.goldPrimary)
                    Text("回忆刚才谁在做奇怪动作、谁在频繁低头偷看、谁和谁眼神对上了！讨论结束后由房主发起投票放逐。")
                        .font(VPTypography.body(13))
                        .foregroundColor(VPTheme.textSecondary)
                }
            }

            rosterOverviewCard(state)

            if isHost {
                VPPrimaryButton(title: "结束讨论 · 发起放逐投票", systemImage: "hand.raised.fill") {
                    VPHaptics.medium()
                    session.sendGameAction("discussion.start_vote")
                }
            } else {
                Text("等待房主发起放逐投票...")
                    .font(VPTypography.caption(12))
                    .foregroundColor(VPTheme.textTertiary)
            }
        }
    }

    // MARK: - 6. Voting Phase

    private func votingView(_ state: FoolKillerGameState) -> some View {
        let meAlive = meStatus(state)?.alive ?? false
        let priv = state.myPrivate
        let alivePlayers = state.players.filter(\.alive)

        return VStack(spacing: 16) {
            VPLuxuryCard(padding: 14) {
                HStack {
                    Text("已投票人数")
                        .font(VPTypography.caption(13))
                        .foregroundColor(VPTheme.textSecondary)
                    Spacer()
                    Text("\(state.votedPlayerIds.count) / \(state.aliveCount)")
                        .font(VPTypography.code(14, weight: .bold))
                        .foregroundColor(VPTheme.goldPrimary)
                }
            }

            if !meAlive {
                VPLuxuryCard(padding: 16) {
                    Text("你已出局，无法参与本轮投票。")
                        .font(VPTypography.body(14))
                        .foregroundColor(VPTheme.textSecondary)
                }
            } else if priv.hasVoted {
                VPLuxuryCard(padding: 18, highlightBorder: true) {
                    VStack(spacing: 8) {
                        Image(systemName: "checkmark.seal.fill")
                            .font(.system(size: 28))
                            .foregroundColor(VPTheme.accentEmerald)
                        let votedText = (priv.myVoteTarget?.isEmpty ?? true)
                            ? "你选择了弃票"
                            : "你投票放逐：\(state.playerLabel(by: priv.myVoteTarget!))"
                        Text(votedText)
                            .font(VPTypography.headline(15))
                            .foregroundColor(VPTheme.textPrimary)
                        Text("等待其他存活玩家完成投票...")
                            .font(VPTypography.caption(12))
                            .foregroundColor(VPTheme.textSecondary)
                    }
                    .frame(maxWidth: .infinity)
                }
            } else {
                VPLuxuryCard(padding: 16, highlightBorder: true) {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("选择你要放逐的玩家（平票无人出局）")
                            .font(VPTypography.headline(15))
                            .foregroundColor(VPTheme.textPrimary)

                        playerSelectGrid(
                            players: alivePlayers,
                            selectedId: selectedVoteTargetId,
                            accent: VPTheme.goldPrimary
                        ) { target in
                            VPHaptics.light()
                            selectedVoteTargetId = target.id
                        }

                        VPPrimaryButton(
                            title: selectedVoteTargetId == nil ? "请先选择投票对象" : "确认投票给 \(state.playerLabel(by: selectedVoteTargetId!))",
                            systemImage: "checkmark.circle.fill",
                            isDisabled: selectedVoteTargetId == nil
                        ) {
                            guard let tid = selectedVoteTargetId else { return }
                            VPHaptics.medium()
                            session.sendGameAction("vote.submit", data: ["targetId": tid])
                        }

                        VPSecondaryButton(title: "本轮弃票", systemImage: "minus.circle", tint: VPTheme.textSecondary) {
                            VPHaptics.light()
                            session.sendGameAction("vote.submit", data: ["targetId": ""])
                        }
                    }
                }
            }
        }
    }

    // MARK: - 7. Vote Result Phase

    private func voteResultView(_ state: FoolKillerGameState) -> some View {
        let outcome = state.lastVoteOutcome
        return VStack(spacing: 16) {
            VPLuxuryCard(padding: 18, highlightBorder: true) {
                VStack(spacing: 10) {
                    Image(systemName: (outcome?.isTie ?? true) ? "equal.circle.fill" : "person.crop.circle.badge.xmark")
                        .font(.system(size: 34))
                        .foregroundColor((outcome?.isTie ?? true) ? VPTheme.goldPrimary : VPTheme.accentEvil)
                    Text(outcome?.summary ?? "投票已结束")
                        .font(VPTypography.headline(16))
                        .foregroundColor(VPTheme.textPrimary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
            }

            if let outcome {
                VPLuxuryCard(padding: 14) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("本轮票型明细")
                            .font(VPTypography.headline(14))
                            .foregroundColor(VPTheme.goldPrimary)
                        ForEach(outcome.records, id: \.voterId) { rec in
                            HStack {
                                Text(state.playerLabel(by: rec.voterId))
                                    .font(VPTypography.caption(12, weight: .semibold))
                                    .foregroundColor(VPTheme.textPrimary)
                                Spacer()
                                Image(systemName: "arrow.right")
                                    .font(.system(size: 10))
                                    .foregroundColor(VPTheme.textTertiary)
                                Spacer()
                                Text(rec.targetId.isEmpty ? "弃票" : state.playerLabel(by: rec.targetId))
                                    .font(VPTypography.caption(12, weight: .semibold))
                                    .foregroundColor(rec.targetId.isEmpty ? VPTheme.textTertiary : VPTheme.goldLight)
                            }
                            .padding(.vertical, 4)
                        }
                    }
                }
            }

            if isHost {
                VPPrimaryButton(title: "进入第 \(state.currentRound + 1) 轮互动", systemImage: "arrow.right.circle.fill") {
                    VPHaptics.medium()
                    session.sendGameAction("vote.continue")
                }
            } else {
                Text("等待房主开启下一轮...")
                    .font(VPTypography.caption(12))
                    .foregroundColor(VPTheme.textTertiary)
            }
        }
    }

    // MARK: - 8. Game Over Phase

    private func gameOverView(_ state: FoolKillerGameState) -> some View {
        let goodWin = state.winner == "good"
        let ff = state.friendlyFireEnd ?? false
        return VStack(spacing: 16) {
            VPLuxuryCard(padding: 22, highlightBorder: true) {
                VStack(spacing: 12) {
                    Image(systemName: ff ? "flame.fill" : (goodWin ? "crown.fill" : "theatermasks.fill"))
                        .font(.system(size: 42))
                        .foregroundColor(goodWin ? VPTheme.accentGood : VPTheme.accentEvil)

                    Text(ff ? "惊天乌龙 · 好人躺赢！" : (goodWin ? "好人阵营获胜！" : "杀手阵营获胜！"))
                        .font(VPTypography.title(24))
                        .foregroundColor(goodWin ? VPTheme.accentGood : VPTheme.accentEvil)

                    Text(state.winReason ?? "")
                        .font(VPTypography.body(14))
                        .foregroundColor(VPTheme.textSecondary)
                        .multilineTextAlignment(.center)

                    if let sig = state.revealedSignal {
                        Divider().background(VPTheme.goldHairline)
                        VStack(spacing: 4) {
                            Text("本局秘密接头暗号（\(sig.categoryLabel)）")
                                .font(VPTypography.caption(11))
                                .foregroundColor(VPTheme.textTertiary)
                            Text("「\(sig.title)」")
                                .font(VPTypography.headline(16))
                                .foregroundColor(VPTheme.goldLight)
                        }
                    }
                }
                .frame(maxWidth: .infinity)
            }

            // Full Role Reveal
            if let revealed = state.revealedRoles {
                VPLuxuryCard(padding: 16) {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("全员身份揭晓")
                            .font(VPTypography.headline(15))
                            .foregroundColor(VPTheme.goldPrimary)

                        ForEach(revealed, id: \.playerId) { item in
                            let p = state.player(by: item.playerId)
                            let accent = item.role.isEvil ? VPTheme.accentEvil : VPTheme.accentGood
                            HStack(spacing: 10) {
                                VPAvatarView(avatarId: p?.avatarId ?? "crown", size: 34, showGoldRing: item.role.isBoss)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(state.playerLabel(by: item.playerId))
                                        .font(VPTypography.body(13, weight: .semibold))
                                        .foregroundColor(VPTheme.textPrimary)
                                    if let badge = p?.elimBadgeText {
                                        Text(badge)
                                            .font(VPTypography.caption(10))
                                            .foregroundColor(VPTheme.textTertiary)
                                    }
                                }
                                Spacer()
                                if item.linked == true {
                                    Text("已接头")
                                        .font(VPTypography.caption(10, weight: .semibold))
                                        .foregroundColor(VPTheme.goldPrimary)
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 3)
                                        .background(Capsule().fill(VPTheme.goldPrimary.opacity(0.16)))
                                }
                                Text(item.role.name)
                                    .font(VPTypography.caption(12, weight: .bold))
                                    .foregroundColor(accent)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 4)
                                    .background(Capsule().fill(accent.opacity(0.16)))
                            }
                            .padding(.vertical, 3)
                        }
                    }
                }
            }

            if isHost {
                VPPrimaryButton(title: "返回房间 · 再来一局", systemImage: "arrow.counterclockwise") {
                    VPHaptics.medium()
                    session.returnToLobby()
                }
            }
        }
    }

    // MARK: - Shared Cards & Sheets

    private func secretIdentityCard(_ state: FoolKillerGameState, alwaysVisible: Bool, toggleable: Bool) -> some View {
        let priv = state.myPrivate
        let accent = priv.role.isEvil ? VPTheme.accentEvil : VPTheme.accentGood
        return VPLuxuryCard(padding: 18, highlightBorder: alwaysVisible) {
            VStack(spacing: 12) {
                HStack {
                    Text("我的私密身份卡")
                        .font(VPTypography.caption(12, weight: .semibold))
                        .foregroundColor(VPTheme.textSecondary)
                    Spacer()
                    if toggleable {
                        Button {
                            VPHaptics.light()
                            revealSecretCard.toggle()
                        } label: {
                            Label(revealSecretCard ? "隐藏身份" : "点击查看", systemImage: revealSecretCard ? "eye.slash.fill" : "eye.fill")
                                .font(VPTypography.caption(12, weight: .semibold))
                                .foregroundColor(VPTheme.goldPrimary)
                        }
                    }
                }

                if alwaysVisible {
                    Text(priv.role.name)
                        .font(VPTypography.title(28))
                        .foregroundColor(accent)
                    Text(priv.role.description)
                        .font(VPTypography.body(13))
                        .foregroundColor(VPTheme.textSecondary)
                        .multilineTextAlignment(.center)

                    if let sig = priv.secretSignal {
                        Divider().background(VPTheme.goldHairline)
                        VStack(spacing: 6) {
                            Text("本局秘密接头暗号 · \(sig.categoryLabel)")
                                .font(VPTypography.caption(11, weight: .semibold))
                                .foregroundColor(VPTheme.goldPrimary)
                            Text("「\(sig.title)」")
                                .font(VPTypography.headline(18))
                                .foregroundColor(VPTheme.goldLight)
                            Text(sig.hint)
                                .font(VPTypography.caption(12))
                                .foregroundColor(VPTheme.textSecondary)
                                .multilineTextAlignment(.center)
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity)
                        .background(RoundedRectangle(cornerRadius: 12).fill(VPTheme.bgElevated))
                    }
                } else {
                    VStack(spacing: 8) {
                        Image(systemName: "lock.shield.fill")
                            .font(.system(size: 32))
                            .foregroundColor(VPTheme.goldPrimary.opacity(0.8))
                        Text("已防偷窥隐藏 · 点击右上角查看身份与暗号")
                            .font(VPTypography.caption(12))
                            .foregroundColor(VPTheme.textTertiary)
                    }
                    .padding(.vertical, 16)
                }
            }
        }
    }

    private func rosterOverviewCard(_ state: FoolKillerGameState) -> some View {
        VPLuxuryCard(padding: 14) {
            VStack(alignment: .leading, spacing: 10) {
                Text("场上座位状态")
                    .font(VPTypography.headline(14))
                    .foregroundColor(VPTheme.textPrimary)

                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                    ForEach(state.players) { p in
                        HStack(spacing: 8) {
                            VPAvatarView(avatarId: p.avatarId, size: 30, showGoldRing: p.isHost)
                                .opacity(p.alive ? 1 : 0.35)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("\(p.seat)号 \(p.nickname)")
                                    .font(VPTypography.caption(12, weight: .semibold))
                                    .foregroundColor(p.alive ? VPTheme.textPrimary : VPTheme.textTertiary)
                                    .lineLimit(1)
                                Text(p.alive ? "存活" : (p.elimBadgeText ?? "已出局"))
                                    .font(VPTypography.caption(10))
                                    .foregroundColor(p.alive ? VPTheme.accentEmerald : VPTheme.accentEvil)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(8)
                        .background(RoundedRectangle(cornerRadius: 10).fill(VPTheme.bgElevated.opacity(p.alive ? 1 : 0.45)))
                    }
                }
            }
        }
    }

    private func playerSelectGrid(
        players: [FoolKillerPlayerStatus],
        selectedId: String?,
        accent: Color,
        highlightBadgeId: String? = nil,
        highlightBadgeText: String? = nil,
        onSelect: @escaping (FoolKillerPlayerStatus) -> Void
    ) -> some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
            ForEach(players) { p in
                let isSelected = selectedId == p.id
                let isBounty = highlightBadgeId == p.id
                Button {
                    onSelect(p)
                } label: {
                    HStack(spacing: 8) {
                        VPAvatarView(avatarId: p.avatarId, size: 32, showGoldRing: isSelected)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(p.seat)号 \(p.nickname)")
                                .font(VPTypography.caption(12, weight: .semibold))
                                .foregroundColor(VPTheme.textPrimary)
                                .lineLimit(1)
                            if isBounty, let badge = highlightBadgeText {
                                Text(badge)
                                    .font(VPTypography.caption(10, weight: .bold))
                                    .foregroundColor(VPTheme.goldLight)
                            }
                        }
                        Spacer(minLength: 0)
                        if isSelected {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: 14))
                                .foregroundColor(accent)
                        }
                    }
                    .padding(10)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(isSelected ? accent.opacity(0.18) : VPTheme.bgElevated)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(isSelected ? accent : (isBounty ? VPTheme.goldPrimary : VPTheme.goldHairline), lineWidth: isSelected ? 1.4 : 0.7)
                    )
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func identitySheet(_ state: FoolKillerGameState) -> some View {
        ZStack {
            VPBackground()
            VStack(spacing: 16) {
                HStack {
                    Text("我的秘密身份与暗号")
                        .font(VPTypography.headline(18))
                        .foregroundColor(VPTheme.textPrimary)
                    Spacer()
                    Button("关闭") { showIdentitySheet = false }
                        .foregroundColor(VPTheme.goldPrimary)
                }
                secretIdentityCard(state, alwaysVisible: true, toggleable: false)
                Spacer()
            }
            .padding(VPTheme.pagePadding)
        }
    }

    private func historySheet(_ state: FoolKillerGameState) -> some View {
        ZStack {
            VPBackground()
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("对局时间轴")
                        .font(VPTypography.headline(18))
                        .foregroundColor(VPTheme.textPrimary)
                    Spacer()
                    Button("关闭") { showHistorySheet = false }
                        .foregroundColor(VPTheme.goldPrimary)
                }
                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(Array(state.historyLog.reversed().enumerated()), id: \.offset) { _, line in
                            Text("• \(line)")
                                .font(VPTypography.body(13))
                                .foregroundColor(VPTheme.textSecondary)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(VPTheme.pagePadding)
        }
    }
}
