import SwiftUI
import Combine

struct FoolKillerStageView: View {
    @ObservedObject var session: RoomSessionStore
    let profile: PlayerProfile

    @StateObject private var voiceGod = AvalonVoiceGod()
    @State private var revealSecretCard = false
    @State private var showIdentitySheet = false
    @State private var showHistorySheet = false
    @State private var showRulesSheet = false

    @State private var selectedMissionTargetId: String? = nil
    @State private var pendingShootTarget: FoolKillerPlayerStatus? = nil
    @State private var showShootConfirmAlert = false

    @State private var selectedBossPickId: String? = nil

    @State private var selectedVoteTargetId: String? = nil // nil = not picked yet, "" = abstain
    @State private var showVoteConfirmAlert = false
    @State private var showForceFinishVoteAlert = false

    @State private var localSuspectId: String? = nil // Local-only cover note for civilians/boss
    @State private var nowMs: Int64 = Int64(Date().timeIntervalSince1970 * 1000)
    @State private var clockOffsetMs: Int64 = 0
    @State private var showReturnLobbyConfirm = false
    @State private var showLeaveRoomConfirm = false
    @State private var copiedRoomCode = false

    private let timer = Timer.publish(every: 0.5, on: .main, in: .common).autoconnect()

    private var adjustedNowMs: Int64 {
        nowMs + clockOffsetMs
    }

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
        case "mission": return Color(hex: 0xD46A5A)
        case "boss_pick": return VPTheme.accentEvil
        case "voting": return VPTheme.goldPrimary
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
                            GameRulesEntryCard(gameId: "fool_killer", gameName: "笨蛋杀手") {
                                showRulesSheet = true
                            }
                        }
                        .padding(.horizontal, VPTheme.pagePadding)
                        .padding(.bottom, 32)
                    }
                }
                .onAppear {
                    let localNow = Int64(Date().timeIntervalSince1970 * 1000)
                    nowMs = localNow
                    if let serverNow = state.serverNow {
                        clockOffsetMs = serverNow - localNow
                    }
                    voiceGod.configure(baseURL: session.config.httpBaseURL, roomCode: state.roomCode)
                    voiceGod.handleCue(state.voiceCue)
                }
                .onChange(of: state.serverNow) { newServerNow in
                    if let serverNow = newServerNow {
                        let localNow = Int64(Date().timeIntervalSince1970 * 1000)
                        nowMs = localNow
                        clockOffsetMs = serverNow - localNow
                    }
                }
                .onChange(of: state.voiceCue) { newCue in
                    voiceGod.configure(baseURL: session.config.httpBaseURL, roomCode: state.roomCode)
                    voiceGod.handleCue(newCue)
                }
                .onChange(of: state.phase) { newPhase in
                    selectedMissionTargetId = nil
                    pendingShootTarget = nil
                    selectedBossPickId = nil
                    selectedVoteTargetId = nil
                    if newPhase == "briefing" {
                        localSuspectId = nil
                        revealSecretCard = false
                    }
                }
                .onChange(of: state.phaseStartedAt) { _ in
                    if state.phase == "briefing" {
                        localSuspectId = nil
                        revealSecretCard = false
                    }
                }
                .onReceive(timer) { date in
                    nowMs = Int64(Date().timeIntervalSince1970 * 1000)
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
                .sheet(isPresented: $showRulesSheet) {
                    GameRulesSheet(gameId: "fool_killer", gameName: "笨蛋杀手")
                }
                .alert("确认开枪击杀？", isPresented: $showShootConfirmAlert, presenting: pendingShootTarget) { target in
                    Button("取消", role: .cancel) {
                        pendingShootTarget = nil
                    }
                    Button("确认开枪", role: .destructive) {
                        VPHaptics.medium()
                        session.sendGameAction("mission.shoot", data: ["targetId": target.id])
                        selectedMissionTargetId = nil
                        pendingShootTarget = nil
                    }
                } message: { target in
                    Text("确认向 \(target.seat)号 \(target.nickname) 开枪吗？\n杀错将浪费 1 发子弹且好人不出局；误杀老板将直接判好人获胜！")
                }
                .alert("结束当前对局并返回大厅？", isPresented: $showReturnLobbyConfirm) {
                    Button("取消", role: .cancel) {}
                    Button("返回大厅", role: .destructive) {
                        VPHaptics.warning()
                        session.returnToLobby()
                    }
                } message: {
                    Text("所有玩家都将回到房间等待界面，当前对局进度不会保留。")
                }
                .alert("离开当前房间？", isPresented: $showLeaveRoomConfirm) {
                    Button("取消", role: .cancel) {}
                    Button("离开房间", role: .destructive) {
                        VPHaptics.light()
                        session.leaveRoom()
                    }
                } message: {
                    Text("离开后将断开与本局房间的连接，你仍可通过房间码重新加入。")
                }
                .alert("确认提交最终投票？", isPresented: $showVoteConfirmAlert) {
                    Button("取消", role: .cancel) {}
                    Button("确认投票", role: .destructive) {
                        if let choice = selectedVoteTargetId {
                            VPHaptics.medium()
                            session.sendGameAction("vote.submit", data: ["targetId": choice])
                        }
                    }
                } message: {
                    if let choice = selectedVoteTargetId, !choice.isEmpty {
                        Text("确认投票放逐「\(state.playerLabel(by: choice))」吗？\n投出老板即好人获胜，投错或平票则坏人获胜！")
                    } else {
                        Text("确认本轮「弃票」吗？\n若最终未能投出老板，坏人阵营将获胜！")
                    }
                }
                .alert("强制结束投票？", isPresented: $showForceFinishVoteAlert) {
                    Button("取消", role: .cancel) {}
                    Button("强制结算", role: .destructive) {
                        VPHaptics.warning()
                        session.sendGameAction("vote.force_finish")
                    }
                } message: {
                    Text("尚未投票的存活玩家将自动计为弃票，并立即揭晓最终结果。")
                }
            } else {
                VStack(spacing: 14) {
                    ProgressView().tint(VPTheme.goldPrimary)
                    Text("正在发牌与生成接头动作...")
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
                HStack(spacing: 5) {
                    Image(systemName: "eye.fill")
                        .font(.system(size: 12, weight: .semibold))
                    Text(state.myPrivate.role.isBoss ? "身份/目标" : "身份/暗号")
                        .font(VPTypography.caption(12, weight: .semibold))
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
                .foregroundColor(VPTheme.goldLight)
                .padding(.horizontal, 10)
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

            Spacer(minLength: 4)

            Button {
                UIPasteboard.general.string = state.roomCode
                VPHaptics.success()
                copiedRoomCode = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                    copiedRoomCode = false
                }
            } label: {
                HStack(spacing: 4) {
                    Text(copiedRoomCode ? "已复制" : state.roomCode)
                        .font(VPTypography.code(12, weight: .bold))
                        .tracking(copiedRoomCode ? 0 : 1.0)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                    Image(systemName: copiedRoomCode ? "checkmark" : "doc.on.doc")
                        .font(.system(size: 10, weight: .semibold))
                }
                .foregroundColor(copiedRoomCode ? VPTheme.accentEmerald : VPTheme.textSecondary)
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(Capsule().fill(VPTheme.bgElevated))
                .overlay(Capsule().strokeBorder(VPTheme.goldHairline, lineWidth: 0.7))
            }
            .buttonStyle(.plain)

            Spacer(minLength: 4)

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

            if isHost {
                Button {
                    VPHaptics.light()
                    showReturnLobbyConfirm = true
                } label: {
                    Image(systemName: "arrow.uturn.backward")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(VPTheme.textSecondary)
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(VPTheme.bgElevated))
                }
            }

            Button {
                VPHaptics.light()
                showLeaveRoomConfirm = true
            } label: {
                Image(systemName: "rectangle.portrait.and.arrow.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(VPTheme.textSecondary)
                    .frame(width: 34, height: 34)
                    .background(Circle().fill(VPTheme.bgElevated))
            }
        }
    }

    // MARK: - Round Status Header

    private func roundStatusHeader(_ state: FoolKillerGameState) -> some View {
        VPLuxuryCard(padding: 14) {
            VStack(spacing: 12) {
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("笨蛋杀手 · 第 \(state.currentRound) 轮")
                            .font(VPTypography.caption(11, weight: .semibold))
                            .foregroundColor(Color(hex: 0xD46A5A))
                        Text(phaseLabel(state.phase))
                            .font(VPTypography.headline(17))
                            .foregroundColor(VPTheme.textPrimary)
                    }
                    Spacer()

                    VStack(alignment: .trailing, spacing: 2) {
                        Text("击杀 \(state.successfulKills) / \(state.targetKills)")
                            .font(VPTypography.code(14, weight: .bold))
                            .foregroundColor(state.successfulKills >= state.targetKills ? VPTheme.accentEvil : VPTheme.goldPrimary)
                        Text("存活 \(state.aliveCount) / \(state.players.count)")
                            .font(VPTypography.caption(11))
                            .foregroundColor(VPTheme.textSecondary)
                    }
                }

                // Bullet indicator bar
                HStack(spacing: 8) {
                    Text("剩余子弹")
                        .font(VPTypography.caption(11, weight: .semibold))
                        .foregroundColor(VPTheme.textSecondary)

                    HStack(spacing: 6) {
                        ForEach(0..<state.totalBullets, id: \.self) { idx in
                            let active = idx < state.bulletsLeft
                            Capsule()
                                .fill(active ? Color(hex: 0xD46A5A) : VPTheme.bgElevated)
                                .frame(width: 24, height: 8)
                                .overlay(
                                    Capsule().strokeBorder(active ? Color(hex: 0xD46A5A).opacity(0.6) : VPTheme.goldHairline, lineWidth: 0.7)
                                )
                        }
                    }

                    Spacer()

                    Text("\(state.bulletsLeft) / \(state.totalBullets) 发")
                        .font(VPTypography.code(12, weight: .bold))
                        .foregroundColor(state.bulletsLeft <= 1 ? VPTheme.accentEvil : VPTheme.textPrimary)
                }

                // Eliminated / muted players chips
                let deadPlayers = state.players.filter { !$0.alive }
                if !deadPlayers.isEmpty {
                    HStack(spacing: 6) {
                        Image(systemName: "speaker.slash.fill")
                            .font(.system(size: 11))
                            .foregroundColor(VPTheme.accentEvil)
                        Text("已出局禁言：\(deadPlayers.map { "\($0.seat)号 \($0.nickname)" }.joined(separator: "、"))")
                            .font(VPTypography.caption(11))
                            .foregroundColor(VPTheme.textSecondary)
                            .lineLimit(2)
                        Spacer()
                    }
                    .padding(.top, 2)
                }
            }
        }
    }

    // MARK: - Voice God Banner

    private func voiceGodBanner(_ state: FoolKillerGameState) -> some View {
        let isMatchingCue = voiceGod.activeCueId == state.voiceCue.id
        let displayText = isMatchingCue && voiceGod.isSpeaking && !voiceGod.currentLine.isEmpty
            ? voiceGod.currentLine
            : state.voiceCue.text

        return HStack(spacing: 10) {
            Image(systemName: voiceGod.isSpeaking ? "waveform" : "quote.bubble.fill")
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(VPTheme.goldPrimary)
                .frame(width: 28, height: 28)
                .background(Circle().fill(VPTheme.goldPrimary.opacity(0.14)))

            Text(displayText)
                .font(VPTypography.body(13))
                .foregroundColor(VPTheme.textPrimary)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 4)

            Button {
                VPHaptics.light()
                let lines = state.voiceCue.sequence?.isEmpty == false ? state.voiceCue.sequence! : [state.voiceCue.text]
                voiceGod.configure(baseURL: session.config.httpBaseURL, roomCode: state.roomCode)
                voiceGod.replay(lines, cueId: state.voiceCue.id)
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(VPTheme.goldLight)
                    .frame(width: 28, height: 28)
                    .background(Circle().fill(VPTheme.bgElevated))
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(VPTheme.bgSurface.opacity(0.88))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(VPTheme.goldHairline, lineWidth: 0.7)
        )
    }

    // MARK: - Phase Router

    @ViewBuilder
    private func phaseContent(_ state: FoolKillerGameState) -> some View {
        switch state.phase {
        case "briefing":
            briefingView(state)
        case "mission":
            missionView(state)
        case "boss_pick":
            bossPickView(state)
        case "voting":
            votingView(state)
        case "game_over":
            gameOverView(state)
        default:
            Text("未知阶段：\(state.phase)")
                .foregroundColor(VPTheme.textSecondary)
        }
    }

    // MARK: - Phase 1: Briefing (5s Mandatory Lock)

    private func briefingView(_ state: FoolKillerGameState) -> some View {
        let priv = state.myPrivate
        let isConfirmed = state.briefingReadyIds.contains(profile.id)
        let lockRemainMs = max(0, state.briefingUnlockAt - adjustedNowMs)
        let lockRemainSec = Int((lockRemainMs + 999) / 1000)
        let isLocked = lockRemainMs > 0

        return VStack(spacing: 16) {
            VPLuxuryCard(padding: 18, highlightBorder: revealSecretCard) {
                VStack(spacing: 14) {
                    HStack {
                        Text("你的秘密身份")
                            .font(VPTypography.caption(12, weight: .semibold))
                            .foregroundColor(VPTheme.textSecondary)
                        Spacer()
                        Button {
                            VPHaptics.light()
                            withAnimation(.easeInOut(duration: 0.2)) {
                                revealSecretCard.toggle()
                            }
                        } label: {
                            Label(revealSecretCard ? "隐藏身份" : "点击查看", systemImage: revealSecretCard ? "eye.slash" : "eye")
                                .font(VPTypography.caption(12, weight: .semibold))
                                .foregroundColor(VPTheme.goldLight)
                        }
                    }

                    if revealSecretCard {
                        roleRevealBlock(priv: priv, state: state)
                    } else {
                        Button {
                            VPHaptics.medium()
                            withAnimation(.easeInOut(duration: 0.2)) {
                                revealSecretCard = true
                            }
                        } label: {
                            VStack(spacing: 10) {
                                Image(systemName: "hand.tap.fill")
                                    .font(.system(size: 28))
                                    .foregroundColor(VPTheme.goldPrimary)
                                Text("确认周围无人窥屏后，点击翻转查看身份")
                                    .font(VPTypography.body(13))
                                    .foregroundColor(VPTheme.textSecondary)
                                Text("强制看牌 5 秒，倒计时结束后方可点击确认")
                                    .font(VPTypography.caption(11))
                                    .foregroundColor(VPTheme.textTertiary)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 24)
                            .background(RoundedRectangle(cornerRadius: 14).fill(VPTheme.bgElevated))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            VPLuxuryCard(padding: 14) {
                HStack {
                    Text("已确认玩家")
                        .font(VPTypography.caption(12, weight: .semibold))
                        .foregroundColor(VPTheme.textSecondary)
                    Spacer()
                    Text("\(state.briefingReadyIds.count) / \(state.players.count)")
                        .font(VPTypography.code(13, weight: .bold))
                        .foregroundColor(VPTheme.goldPrimary)
                }
            }

            if !isConfirmed {
                VPPrimaryButton(
                    title: isLocked ? "请仔细查看身份（\(lockRemainSec)s）" : "我已确认",
                    systemImage: isLocked ? "lock.fill" : "checkmark.circle.fill",
                    isDisabled: isLocked
                ) {
                    VPHaptics.medium()
                    revealSecretCard = false
                    session.sendGameAction("briefing.confirm")
                }
            } else {
                Text("你已确认身份，等待其他玩家确认...")
                    .font(VPTypography.body(13))
                    .foregroundColor(VPTheme.goldLight)
                    .padding(.vertical, 6)
            }

            if isHost && !isLocked && state.briefingReadyIds.count < state.players.count {
                VPSecondaryButton(title: "房主：全员就绪，强制开始任务", systemImage: "forward.fill") {
                    VPHaptics.light()
                    session.sendGameAction("briefing.finish")
                }
            }
        }
    }

    // MARK: - Phase 2: Mission (Combined Mingle + Assassination)

    private func missionView(_ state: FoolKillerGameState) -> some View {
        let priv = state.myPrivate
        let meAlive = meStatus(state)?.alive ?? false
        let aliveOthers = state.players.filter { $0.alive && $0.id != profile.id }
        let isWakingUp = (state.wakeUpAt ?? 0) > adjustedNowMs

        return VStack(spacing: 16) {
            if isWakingUp {
                VPLuxuryCard(padding: 24, highlightBorder: true) {
                    VStack(spacing: 12) {
                        Image(systemName: "sunrise.fill")
                            .font(.system(size: 34))
                            .foregroundColor(VPTheme.goldPrimary)
                        Text("老板已确认目标，请准备睁眼...")
                            .font(VPTypography.headline(16))
                            .foregroundColor(VPTheme.textPrimary)
                        Text("天亮即将继续任务")
                            .font(VPTypography.caption(12))
                            .foregroundColor(VPTheme.textSecondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                }
            } else {
                // Recent shot outcome banner
                if let last = state.lastShotOutcome {
                    VPLuxuryCard(padding: 14) {
                        HStack(spacing: 10) {
                            Image(systemName: last.hit ? "target" : "wind")
                                .font(.system(size: 16, weight: .bold))
                                .foregroundColor(last.hit ? VPTheme.accentEvil : VPTheme.textSecondary)
                            Text("上一枪：\(last.summary)")
                                .font(VPTypography.caption(12))
                                .foregroundColor(VPTheme.textPrimary)
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer()
                        }
                    }
                }

                // Eliminated / muted player banner
                if !meAlive {
                    VPLuxuryCard(padding: 16) {
                        HStack(spacing: 10) {
                            Image(systemName: "speaker.slash.fill")
                                .font(.system(size: 20))
                                .foregroundColor(VPTheme.accentEvil)
                            VStack(alignment: .leading, spacing: 4) {
                                Text("你已被暗杀出局")
                                    .font(VPTypography.headline(15))
                                    .foregroundColor(VPTheme.accentEvil)
                                Text("本局请保持闭嘴不要发言，最终投票也无法参与。")
                                    .font(VPTypography.caption(12))
                                    .foregroundColor(VPTheme.textSecondary)
                            }
                            Spacer()
                        }
                    }
                }

                // Boss quick reminder (target + signal)
                if priv.role.isBoss, let tid = priv.currentTargetId {
                    VPLuxuryCard(padding: 14, highlightBorder: true) {
                        HStack(spacing: 12) {
                            Image(systemName: "scope")
                                .font(.system(size: 20, weight: .bold))
                                .foregroundColor(VPTheme.accentEvil)
                            VStack(alignment: .leading, spacing: 3) {
                                Text("本轮指定击杀目标（仅老板可见）")
                                    .font(VPTypography.caption(11, weight: .semibold))
                                    .foregroundColor(VPTheme.textSecondary)
                                Text(state.playerLabel(by: tid))
                                    .font(VPTypography.headline(16))
                                    .foregroundColor(VPTheme.accentEvil)
                            }
                            Spacer()
                            Button {
                                VPHaptics.light()
                                showIdentitySheet = true
                            } label: {
                                Text("看暗号")
                                    .font(VPTypography.caption(11, weight: .semibold))
                                    .foregroundColor(VPTheme.goldLight)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(Capsule().fill(VPTheme.bgElevated))
                            }
                        }
                    }
                }

                // Unified anti-shoulder-surfing player grid for all alive players
                if meAlive {
                    VPLuxuryCard(padding: 16) {
                        VStack(alignment: .leading, spacing: 12) {
                            if priv.role.isKiller {
                                Label("寻找老板并执行暗杀（余 \(state.bulletsLeft) 发子弹）", systemImage: "scope")
                                    .font(VPTypography.headline(15))
                                    .foregroundColor(VPTheme.accentEvil)
                                Text("在交流中默默认出老板，选中你认为的目标玩家并开枪。杀错浪费 1 发子弹；误杀老板直接判负！")
                                    .font(VPTypography.caption(12))
                                    .foregroundColor(VPTheme.textSecondary)
                            } else {
                                Label("自由交流与本地怀疑笔记（防偷窥）", systemImage: "eye.trianglebadge.exclamationmark")
                                    .font(VPTypography.headline(15))
                                    .foregroundColor(VPTheme.goldPrimary)
                                Text(priv.role.isBoss
                                     ? "请用接头动作暗中引导杀手击杀目标。下方列表可做本地标记，掩护手势防偷窥。"
                                     : "观察谁在做奇怪的接头动作！下方列表可自由点击做本地怀疑笔记（仅自己可见）。")
                                    .font(VPTypography.caption(12))
                                    .foregroundColor(VPTheme.textSecondary)
                            }

                            playerSelectionGrid(
                                players: aliveOthers,
                                selectedId: priv.role.isKiller ? selectedMissionTargetId : localSuspectId,
                                highlightTargetId: priv.role.isBoss ? priv.currentTargetId : nil
                            ) { player in
                                if priv.role.isKiller {
                                    selectedMissionTargetId = (selectedMissionTargetId == player.id) ? nil : player.id
                                } else {
                                    localSuspectId = (localSuspectId == player.id) ? nil : player.id
                                }
                            }

                            if priv.role.isKiller {
                                let chosen = aliveOthers.first { $0.id == selectedMissionTargetId }
                                VPPrimaryButton(
                                    title: chosen != nil ? "开枪击杀 \(chosen!.seat)号 \(chosen!.nickname)" : "请先选择击杀目标",
                                    systemImage: "scope",
                                    isDisabled: chosen == nil || state.bulletsLeft <= 0
                                ) {
                                    if let target = chosen {
                                        VPHaptics.medium()
                                        pendingShootTarget = target
                                        showShootConfirmAlert = true
                                    }
                                }
                            } else {
                                let noted = aliveOthers.first { $0.id == localSuspectId }
                                VPSecondaryButton(
                                    title: noted != nil ? "已本地标记怀疑：\(noted!.seat)号 \(noted!.nickname)" : "点击上方玩家可做本地怀疑标记",
                                    systemImage: "bookmark.fill"
                                ) {
                                    VPHaptics.light()
                                    if localSuspectId != nil {
                                        localSuspectId = nil
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // MARK: - Phase 3: Boss Pick (Night)

    private func bossPickView(_ state: FoolKillerGameState) -> some View {
        let priv = state.myPrivate
        let selectableSet = Set(
            priv.selectableTargetIds ?? state.players.filter { $0.alive && $0.id != profile.id }.map(\.id)
        )

        return VStack(spacing: 16) {
            if let last = state.lastShotOutcome {
                VPLuxuryCard(padding: 14) {
                    HStack(spacing: 10) {
                        Image(systemName: last.hit ? "checkmark.seal.fill" : "xmark.seal.fill")
                            .foregroundColor(last.hit ? VPTheme.accentEvil : VPTheme.textSecondary)
                        Text(last.summary)
                            .font(VPTypography.body(13))
                            .foregroundColor(VPTheme.textPrimary)
                        Spacer()
                    }
                }
            }

            if priv.role.isBoss {
                VPLuxuryCard(padding: 16, highlightBorder: true) {
                    VStack(alignment: .leading, spacing: 12) {
                        Label("天黑 · 请老板指定下一个击杀目标", systemImage: "moon.stars.fill")
                            .font(VPTypography.headline(15))
                            .foregroundColor(VPTheme.accentEvil)

                        playerSelectionGrid(
                            players: state.players,
                            selectedId: selectedBossPickId,
                            highlightTargetId: priv.currentTargetId,
                            highlightLabel: "上轮目标",
                            selectableIds: selectableSet
                        ) { player in
                            selectedBossPickId = player.id
                        }

                        let chosen = state.players.first { $0.id == selectedBossPickId && selectableSet.contains($0.id) }
                        VPPrimaryButton(
                            title: chosen != nil ? "确认下一目标：\(chosen!.seat)号 \(chosen!.nickname)" : "请选择下一个目标",
                            systemImage: "checkmark.circle.fill",
                            isDisabled: chosen == nil
                        ) {
                            if let target = chosen {
                                VPHaptics.medium()
                                session.sendGameAction("boss.select_target", data: ["targetId": target.id])
                            }
                        }
                    }
                }
            } else {
                VPLuxuryCard(padding: 28) {
                    VStack(spacing: 14) {
                        Image(systemName: "moon.zzz.fill")
                            .font(.system(size: 40))
                            .foregroundColor(VPTheme.goldPrimary)
                        Text("天黑请闭眼")
                            .font(VPTypography.title(22))
                            .foregroundColor(VPTheme.textPrimary)
                        Text("请老板睁眼在手机上指定下一个击杀目标，其他玩家请保持闭眼等待播报...")
                            .font(VPTypography.body(13))
                            .foregroundColor(VPTheme.textSecondary)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
                }
            }
        }
    }

    // MARK: - Phase 4: Final Voting (Alive Only + Double Confirmation)

    private func votingView(_ state: FoolKillerGameState) -> some View {
        let priv = state.myPrivate
        let alivePlayers = state.players.filter(\.alive)
        let aliveOthers = alivePlayers.filter { $0.id != profile.id }

        return VStack(spacing: 16) {
            VPLuxuryCard(padding: 14) {
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("最终投票 · 找出幕后老板")
                            .font(VPTypography.headline(15))
                            .foregroundColor(VPTheme.goldPrimary)
                        Text("仅存活玩家可参与投票；投出老板即好人获胜，投错或平票则坏人获胜！")
                            .font(VPTypography.caption(12))
                            .foregroundColor(VPTheme.textSecondary)
                    }
                    Spacer()
                    Text("\(state.votedPlayerIds.count)/\(alivePlayers.count)")
                        .font(VPTypography.code(14, weight: .bold))
                        .foregroundColor(VPTheme.goldLight)
                }
            }

            if !priv.canVote {
                VPLuxuryCard(padding: 22) {
                    VStack(spacing: 10) {
                        Image(systemName: "speaker.slash.fill")
                            .font(.system(size: 30))
                            .foregroundColor(VPTheme.accentEvil)
                        Text("你已出局禁言，无法参与最终投票")
                            .font(VPTypography.headline(15))
                            .foregroundColor(VPTheme.textPrimary)
                        Text("请保持安静，等待存活玩家完成投票并揭晓胜负（已投 \(state.votedPlayerIds.count)/\(alivePlayers.count)）。")
                            .font(VPTypography.caption(12))
                            .foregroundColor(VPTheme.textSecondary)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                }
            } else if priv.hasVoted {
                VPLuxuryCard(padding: 22) {
                    VStack(spacing: 10) {
                        Image(systemName: "checkmark.seal.fill")
                            .font(.system(size: 32))
                            .foregroundColor(VPTheme.goldPrimary)
                        Text("你已完成投票")
                            .font(VPTypography.headline(16))
                            .foregroundColor(VPTheme.textPrimary)
                        if let t = priv.myVoteTarget, !t.isEmpty {
                            Text("你的选择：投给 \(state.playerLabel(by: t))")
                                .font(VPTypography.body(13))
                                .foregroundColor(VPTheme.goldLight)
                        } else {
                            Text("你的选择：弃票")
                                .font(VPTypography.body(13))
                                .foregroundColor(VPTheme.textSecondary)
                        }
                        Text("等待其余存活玩家投票（\(state.votedPlayerIds.count)/\(alivePlayers.count)）...")
                            .font(VPTypography.caption(12))
                            .foregroundColor(VPTheme.textSecondary)
                    }
                    .frame(maxWidth: .infinity)
                }
            } else {
                VPLuxuryCard(padding: 16, highlightBorder: true) {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("请选择你认为的「老板」")
                            .font(VPTypography.headline(15))
                            .foregroundColor(VPTheme.textPrimary)

                        playerSelectionGrid(
                            players: aliveOthers,
                            selectedId: selectedVoteTargetId,
                            highlightTargetId: nil
                        ) { player in
                            selectedVoteTargetId = player.id
                        }

                        Button {
                            VPHaptics.light()
                            selectedVoteTargetId = ""
                        } label: {
                            HStack {
                                Image(systemName: selectedVoteTargetId == "" ? "checkmark.circle.fill" : "circle")
                                    .foregroundColor(selectedVoteTargetId == "" ? VPTheme.goldPrimary : VPTheme.textTertiary)
                                Text("弃票（不投任何人）")
                                    .font(VPTypography.caption(13, weight: .semibold))
                                    .foregroundColor(VPTheme.textSecondary)
                                Spacer()
                            }
                            .padding(12)
                            .background(RoundedRectangle(cornerRadius: 12).fill(VPTheme.bgElevated))
                            .overlay(
                                RoundedRectangle(cornerRadius: 12)
                                    .strokeBorder(selectedVoteTargetId == "" ? VPTheme.goldPrimary : VPTheme.goldHairline, lineWidth: 0.8)
                            )
                        }
                        .buttonStyle(.plain)

                        let submitTitle: String = {
                            guard let choice = selectedVoteTargetId else { return "请先选择投票目标" }
                            if choice.isEmpty { return "确认弃票" }
                            return "投票给 \(state.playerLabel(by: choice))"
                        }()

                        VPPrimaryButton(
                            title: submitTitle,
                            systemImage: "hand.raised.fill",
                            isDisabled: selectedVoteTargetId == nil
                        ) {
                            VPHaptics.medium()
                            showVoteConfirmAlert = true
                        }
                    }
                }
            }

            if isHost && state.votedPlayerIds.count < alivePlayers.count {
                VPSecondaryButton(title: "房主：强制结束投票", systemImage: "forward.end.fill") {
                    VPHaptics.light()
                    showForceFinishVoteAlert = true
                }
            }
        }
    }

    // MARK: - Phase 5: Game Over

    private func gameOverView(_ state: FoolKillerGameState) -> some View {
        let goodWin = state.winner == "good"
        let accent = goodWin ? VPTheme.accentGood : VPTheme.accentEvil

        return VStack(spacing: 16) {
            VPLuxuryCard(padding: 20, highlightBorder: true) {
                VStack(spacing: 12) {
                    Image(systemName: goodWin ? "crown.fill" : "flame.fill")
                        .font(.system(size: 38))
                        .foregroundColor(accent)
                    Text(goodWin ? "好人阵营获胜！" : "老板与杀手获胜！")
                        .font(VPTypography.title(24))
                        .foregroundColor(accent)
                    if let reason = state.winReason {
                        Text(reason)
                            .font(VPTypography.body(13))
                            .foregroundColor(VPTheme.textPrimary)
                            .multilineTextAlignment(.center)
                    }
                    if let sig = state.revealedSignal {
                        HStack(spacing: 6) {
                            Text("本局接头动作：")
                                .font(VPTypography.caption(12))
                                .foregroundColor(VPTheme.textSecondary)
                            Text("「\(sig.title)」")
                                .font(VPTypography.caption(13, weight: .bold))
                                .foregroundColor(VPTheme.goldLight)
                        }
                        .padding(.top, 4)
                    }
                }
                .frame(maxWidth: .infinity)
            }

            if let vote = state.voteOutcome {
                VPLuxuryCard(padding: 16) {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("最终投票明细")
                            .font(VPTypography.headline(15))
                            .foregroundColor(VPTheme.goldPrimary)
                        ForEach(vote.records, id: \.voterId) { rec in
                            HStack {
                                Text(state.playerLabel(by: rec.voterId))
                                    .font(VPTypography.caption(12, weight: .semibold))
                                    .foregroundColor(VPTheme.textPrimary)
                                Spacer()
                                Image(systemName: "arrow.right")
                                    .font(.system(size: 10))
                                    .foregroundColor(VPTheme.textTertiary)
                                Text(rec.targetId.isEmpty ? "弃票" : state.playerLabel(by: rec.targetId))
                                    .font(VPTypography.caption(12, weight: .semibold))
                                    .foregroundColor(rec.targetId.isEmpty ? VPTheme.textSecondary : VPTheme.goldLight)
                            }
                        }
                    }
                }
            }

            if let roles = state.revealedRoles {
                VPLuxuryCard(padding: 16) {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("全员身份复盘")
                            .font(VPTypography.headline(15))
                            .foregroundColor(VPTheme.goldPrimary)

                        ForEach(roles, id: \.playerId) { item in
                            let isEvil = item.role.isEvil
                            HStack {
                                Text(state.playerLabel(by: item.playerId))
                                    .font(VPTypography.body(13))
                                    .foregroundColor(VPTheme.textPrimary)
                                Spacer()
                                Text(item.role.name)
                                    .font(VPTypography.caption(12, weight: .bold))
                                    .foregroundColor(isEvil ? VPTheme.accentEvil : VPTheme.accentGood)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 4)
                                    .background(Capsule().fill((isEvil ? VPTheme.accentEvil : VPTheme.accentGood).opacity(0.14)))
                            }
                        }
                    }
                }
            }

            if isHost {
                VStack(spacing: 10) {
                    VPPrimaryButton(title: "再来一局", systemImage: "arrow.counterclockwise") {
                        VPHaptics.medium()
                        session.startGame(config: state.config, allowPreviewMode: false)
                    }
                    VPSecondaryButton(title: "返回房间大厅", systemImage: "arrow.uturn.backward") {
                        VPHaptics.light()
                        session.returnToLobby()
                    }
                }
            } else {
                VPSecondaryButton(title: "离开房间", systemImage: "rectangle.portrait.and.arrow.right") {
                    VPHaptics.light()
                    session.leaveRoom()
                }
            }
        }
    }

    // MARK: - Shared Helpers

    private func roleRevealBlock(priv: FoolKillerPrivateInfo, state: FoolKillerGameState) -> some View {
        let isEvil = priv.role.isEvil
        let accent = isEvil ? VPTheme.accentEvil : VPTheme.accentGood

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(priv.role.name)
                    .font(VPTypography.title(24))
                    .foregroundColor(accent)
                Spacer()
                Text(isEvil ? "杀手阵营" : "好人阵营")
                    .font(VPTypography.caption(11, weight: .bold))
                    .foregroundColor(accent)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(accent.opacity(0.15)))
            }

            Text(priv.role.description)
                .font(VPTypography.body(13))
                .foregroundColor(VPTheme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            if let sig = priv.secretSignal {
                VStack(alignment: .leading, spacing: 6) {
                    Label("本局接头动作（仅老板与杀手可见）", systemImage: "sparkles")
                        .font(VPTypography.caption(11, weight: .semibold))
                        .foregroundColor(VPTheme.goldPrimary)
                    Text("「\(sig.title)」")
                        .font(VPTypography.headline(17))
                        .foregroundColor(VPTheme.goldLight)
                    Text(sig.hint)
                        .font(VPTypography.caption(12))
                        .foregroundColor(VPTheme.textSecondary)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 12).fill(VPTheme.bgElevated))
                .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(VPTheme.goldHairline, lineWidth: 0.8))
            }

            if priv.role.isBoss, let tid = priv.currentTargetId {
                VStack(alignment: .leading, spacing: 4) {
                    Label("当前需要击杀的目标（仅老板可见）", systemImage: "scope")
                        .font(VPTypography.caption(11, weight: .semibold))
                        .foregroundColor(VPTheme.accentEvil)
                    Text(state.playerLabel(by: tid))
                        .font(VPTypography.headline(18))
                        .foregroundColor(VPTheme.accentEvil)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 12).fill(VPTheme.accentEvil.opacity(0.12)))
                .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(VPTheme.accentEvil.opacity(0.4), lineWidth: 0.8))
            }
        }
    }

    private func playerSelectionGrid(
        players: [FoolKillerPlayerStatus],
        selectedId: String?,
        highlightTargetId: String?,
        highlightLabel: String = "本轮目标",
        selectableIds: Set<String>? = nil,
        onSelect: @escaping (FoolKillerPlayerStatus) -> Void
    ) -> some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
            ForEach(players) { p in
                let isSelectable = selectableIds?.contains(p.id) ?? true
                let selected = isSelectable && selectedId == p.id
                let isTargetHint = isSelectable && highlightTargetId == p.id
                let isExplicitHighlight = selectableIds != nil && isSelectable
                Button {
                    guard isSelectable else { return }
                    VPHaptics.light()
                    onSelect(p)
                } label: {
                    HStack(spacing: 8) {
                        VPAvatarView(avatarId: p.avatarId, size: 32, showGoldRing: selected)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(p.seat)号 \(p.nickname)")
                                .font(VPTypography.caption(12, weight: .semibold))
                                .foregroundColor(isSelectable ? VPTheme.textPrimary : VPTheme.textTertiary)
                                .lineLimit(1)
                            if isTargetHint {
                                Text(highlightLabel)
                                    .font(VPTypography.caption(10, weight: .bold))
                                    .foregroundColor(VPTheme.accentEvil)
                            }
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(10)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(
                                selected ? VPTheme.goldPrimary.opacity(0.22) :
                                isExplicitHighlight ? VPTheme.goldPrimary.opacity(0.08) :
                                VPTheme.bgElevated
                            )
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(
                                selected ? VPTheme.goldPrimary :
                                isTargetHint ? VPTheme.accentEvil.opacity(0.65) :
                                isExplicitHighlight ? VPTheme.goldPrimary.opacity(0.42) :
                                VPTheme.goldHairline.opacity(isSelectable ? 1.0 : 0.35),
                                lineWidth: selected ? 1.4 : (isExplicitHighlight ? 1.0 : 0.7)
                            )
                    )
                    .opacity(isSelectable ? 1.0 : 0.35)
                }
                .buttonStyle(.plain)
                .disabled(!isSelectable)
            }
        }
    }

    private func identitySheet(_ state: FoolKillerGameState) -> some View {
        NavigationView {
            ZStack {
                VPBackground()
                ScrollView {
                    VStack(spacing: 16) {
                        VPLuxuryCard(padding: 18, highlightBorder: true) {
                            roleRevealBlock(priv: state.myPrivate, state: state)
                        }
                    }
                    .padding(VPTheme.pagePadding)
                }
            }
            .navigationTitle("我的身份与信息")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("关闭") { showIdentitySheet = false }
                }
            }
        }
    }

    private func historySheet(_ state: FoolKillerGameState) -> some View {
        NavigationView {
            ZStack {
                VPBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        if !state.shotHistory.isEmpty {
                            VPLuxuryCard(padding: 14) {
                                VStack(alignment: .leading, spacing: 8) {
                                    Text("开枪记录")
                                        .font(VPTypography.headline(14))
                                        .foregroundColor(VPTheme.goldPrimary)
                                    ForEach(Array(state.shotHistory.enumerated()), id: \.offset) { idx, shot in
                                        Text("第 \(idx + 1) 枪：\(shot.summary)")
                                            .font(VPTypography.caption(12))
                                            .foregroundColor(shot.hit ? VPTheme.accentEvil : VPTheme.textSecondary)
                                    }
                                }
                            }
                        }
                        VPLuxuryCard(padding: 14) {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("战局日志")
                                    .font(VPTypography.headline(14))
                                    .foregroundColor(VPTheme.goldPrimary)
                                ForEach(Array(state.historyLog.enumerated()), id: \.offset) { _, line in
                                    Text("• \(line)")
                                        .font(VPTypography.caption(12))
                                        .foregroundColor(VPTheme.textSecondary)
                                }
                            }
                        }
                    }
                    .padding(VPTheme.pagePadding)
                }
            }
            .navigationTitle("对局记录")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("关闭") { showHistorySheet = false }
                }
            }
        }
    }

    private func phaseLabel(_ phase: String) -> String {
        switch phase {
        case "briefing": return "查看身份与接头动作"
        case "mission": return "接头与暗杀任务"
        case "boss_pick": return "天黑 · 老板指定下一目标"
        case "voting": return "最终投票抓老板"
        case "game_over": return "终局复盘"
        default: return phase
        }
    }
}
