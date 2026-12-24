import SwiftUI

struct AvalonStageView: View {
    @ObservedObject var session: RoomSessionStore
    let profile: PlayerProfile

    @StateObject private var voiceGod = AvalonVoiceGod()
    @GestureState private var isHoldingReveal = false
    @State private var showIdentitySheet = false
    @State private var selectedTeamIds: Set<String> = []
    @State private var selectedTargetId: String? = nil
    @State private var showHistorySheet = false
    @State private var showRulesSheet = false
    @State private var showReturnLobbyConfirm = false
    @State private var showLeaveRoomConfirm = false
    @State private var copiedRoomCode = false

    private var state: AvalonGameState? {
        guard let data = session.rawGameState else { return nil }
        return try? JSONDecoder().decode(AvalonGameState.self, from: data)
    }

    private var isHost: Bool {
        session.isHost(profileId: profile.id)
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
                            questBoardHeader(state)
                            voiceGodBanner(state)
                            phaseContent(state)
                            GameRulesEntryCard(gameId: "avalon", gameName: "阿瓦隆") {
                                showRulesSheet = true
                            }
                        }
                        .padding(.horizontal, VPTheme.pagePadding)
                        .padding(.bottom, 32)
                    }
                }
                .onAppear {
                    voiceGod.configure(baseURL: session.config.httpBaseURL, roomCode: state.roomCode)
                    voiceGod.handleCue(state.voiceCue)
                }
                .onChange(of: state.voiceCue.id) { _ in
                    voiceGod.configure(baseURL: session.config.httpBaseURL, roomCode: state.roomCode)
                    voiceGod.handleCue(state.voiceCue)
                }
                .onChange(of: state.phase) { _ in
                    selectedTeamIds.removeAll()
                    selectedTargetId = nil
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
                    GameRulesSheet(gameId: "avalon", gameName: "阿瓦隆")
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
            } else {
                VStack(spacing: 14) {
                    ProgressView().tint(VPTheme.goldPrimary)
                    Text("正在唤醒暗夜圆桌...")
                        .font(VPTypography.body(14))
                        .foregroundColor(VPTheme.textSecondary)
                }
            }
        }
    }

    private var phaseAccentColor: Color {
        switch state?.phase {
        case "assassination": return VPTheme.accentEvil
        case "lady_of_lake": return VPTheme.accentGood
        case "game_over":
            return state?.winner == "good" ? VPTheme.accentGood : VPTheme.accentEvil
        default: return VPTheme.goldPrimary
        }
    }

    // MARK: - Top Bar

    private func topBar(_ state: AvalonGameState) -> some View {
        HStack(spacing: 8) {
            // Identity quick peek button
            Button {
                VPHaptics.light()
                showIdentitySheet = true
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "eye.slash.fill")
                        .font(.system(size: 12))
                    Text("我的身份")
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

            // History log button
            Button {
                VPHaptics.light()
                showHistorySheet = true
            } label: {
                Image(systemName: "list.bullet.rectangle")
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
                        .font(VPTypography.code(11, weight: .bold))
                        .tracking(copiedRoomCode ? 0 : 0.8)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    Image(systemName: copiedRoomCode ? "checkmark" : "doc.on.doc")
                        .font(.system(size: 10, weight: .semibold))
                }
                .foregroundColor(copiedRoomCode ? VPTheme.accentEmerald : VPTheme.textSecondary)
                .padding(.horizontal, 9)
                .padding(.vertical, 7)
                .background(Capsule().fill(VPTheme.bgElevated))
                .overlay(Capsule().strokeBorder(VPTheme.goldHairline, lineWidth: 0.7))
            }
            .buttonStyle(.plain)

            Spacer(minLength: 4)

            // Voice God Mute Toggle
            Button {
                VPHaptics.light()
                voiceGod.isMuted.toggle()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: voiceGod.isMuted ? "speaker.slash.fill" : (voiceGod.isSpeaking ? "waveform" : "speaker.wave.2.fill"))
                        .font(.system(size: 12, weight: .semibold))
                    Text(voiceGod.isMuted ? "已静音" : "语音上帝")
                        .font(VPTypography.caption(11, weight: .semibold))
                }
                .foregroundColor(voiceGod.isMuted ? VPTheme.textSecondary : VPTheme.bgCanvas)
                .padding(.horizontal, 11)
                .padding(.vertical, 7)
                .background(
                    Capsule().fill(voiceGod.isMuted ? VPTheme.bgElevated : VPTheme.goldPrimary)
                )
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
            } else {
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
    }

    // MARK: - Quest Track & Reject Meter

    private func questBoardHeader(_ state: AvalonGameState) -> some View {
        VPLuxuryCard(padding: 16) {
            VStack(spacing: 14) {
                HStack {
                    Text("第 \(state.currentRound) 轮任务")
                        .font(VPTypography.headline(15))
                        .foregroundColor(VPTheme.textPrimary)
                    Spacer()
                    if let leader = state.player(for: state.leaderId) {
                        HStack(spacing: 4) {
                            Image(systemName: "crown.fill")
                                .font(.system(size: 11))
                                .foregroundColor(VPTheme.goldPrimary)
                            Text("队长：\(leader.nickname)")
                                .font(VPTypography.caption(12, weight: .medium))
                                .foregroundColor(VPTheme.goldLight)
                        }
                    }
                }

                // 5 Quest Medallions
                HStack(spacing: 8) {
                    ForEach(state.quests) { quest in
                        let isCurrent = quest.round == state.currentRound && state.phase != "game_over"
                        VStack(spacing: 4) {
                            ZStack {
                                Circle()
                                    .fill(questFillColor(quest))
                                    .frame(width: 44, height: 44)
                                Circle()
                                    .strokeBorder(
                                        isCurrent ? VPTheme.goldLight : VPTheme.goldHairline,
                                        lineWidth: isCurrent ? 2 : 0.8
                                    )
                                    .frame(width: 44, height: 44)

                                if quest.status == "success" {
                                    Image(systemName: "checkmark")
                                        .font(.system(size: 16, weight: .bold))
                                        .foregroundColor(VPTheme.onAccentText)
                                } else if quest.status == "fail" {
                                    Image(systemName: "xmark")
                                        .font(.system(size: 16, weight: .bold))
                                        .foregroundColor(VPTheme.onAccentText)
                                } else {
                                    Text("\(quest.teamSize)")
                                        .font(VPTypography.code(17, weight: .bold))
                                        .foregroundColor(isCurrent ? VPTheme.goldLight : VPTheme.textSecondary)
                                }
                            }

                            Text(quest.failsRequired > 1 ? "2败" : "第\(quest.round)轮")
                                .font(VPTypography.caption(10, weight: quest.failsRequired > 1 ? .bold : .regular))
                                .foregroundColor(quest.failsRequired > 1 ? VPTheme.accentEvil : VPTheme.textSecondary)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }

                // Reject Track + Lady of the Lake
                HStack {
                    HStack(spacing: 5) {
                        Text("否决计数")
                            .font(VPTypography.caption(11))
                            .foregroundColor(VPTheme.textSecondary)
                        ForEach(1...5, id: \.self) { idx in
                            Circle()
                                .fill(idx <= state.rejectCount ? VPTheme.accentEvil : VPTheme.bgElevated)
                                .frame(width: 8, height: 8)
                        }
                        Text("\(state.rejectCount)/5")
                            .font(VPTypography.code(11, weight: .semibold))
                            .foregroundColor(state.rejectCount >= 4 ? VPTheme.accentEvil : VPTheme.textSecondary)
                    }

                    Spacer()

                    if let ladyId = state.ladyHolderId, !ladyId.isEmpty, let holder = state.player(for: ladyId) {
                        HStack(spacing: 4) {
                            Image(systemName: "drop.fill")
                                .font(.system(size: 10))
                                .foregroundColor(VPTheme.accentGood)
                            Text("湖中仙女：\(holder.nickname)")
                                .font(VPTypography.caption(11, weight: .medium))
                                .foregroundColor(VPTheme.accentGood)
                        }
                    }
                }
            }
        }
    }

    private func questFillColor(_ quest: AvalonQuestOutcome) -> Color {
        switch quest.status {
        case "success": return VPTheme.accentGood
        case "fail": return VPTheme.accentEvil
        default: return VPTheme.bgElevated
        }
    }

    // MARK: - Voice God Subtitle Banner

    private func voiceGodBanner(_ state: AvalonGameState) -> some View {
        HStack(spacing: 10) {
            Image(systemName: voiceGod.isSpeaking ? "waveform.circle.fill" : "quote.bubble.fill")
                .font(.system(size: 18))
                .foregroundColor(VPTheme.goldPrimary)
            Text(voiceGod.currentLine.isEmpty ? state.voiceCue.text : voiceGod.currentLine)
                .font(VPTypography.body(13, weight: .medium))
                .foregroundColor(VPTheme.textPrimary)
                .lineSpacing(3)
            Spacer(minLength: 4)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(VPTheme.goldPrimary.opacity(0.09))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(VPTheme.goldPrimary.opacity(0.28), lineWidth: 0.8)
        )
    }

    // MARK: - Phase Dispatcher

    @ViewBuilder
    private func phaseContent(_ state: AvalonGameState) -> some View {
        switch state.phase {
        case "night":
            nightPhaseView(state)
        case "team_proposal":
            teamProposalView(state)
        case "team_vote":
            teamVoteView(state)
        case "vote_result":
            voteResultView(state)
        case "quest_execution":
            questExecutionView(state)
        case "quest_result":
            questResultView(state)
        case "lady_of_lake":
            ladyOfLakeView(state)
        case "assassination":
            assassinationView(state)
        case "game_over":
            gameOverView(state)
        default:
            EmptyView()
        }
    }

    // MARK: - Phase 1: Night & Hold-to-Reveal Identity

    private func nightPhaseView(_ state: AvalonGameState) -> some View {
        let alreadyConfirmed = state.nightReadyIds.contains(profile.id)

        return VStack(spacing: 16) {
            VPLuxuryCard(padding: 20, highlightBorder: true) {
                VStack(spacing: 16) {
                    Text("NIGHT PHASE · 暗夜睁眼")
                        .font(VPTypography.caption(11, weight: .semibold))
                        .tracking(2)
                        .foregroundColor(VPTheme.goldPrimary)

                    // Anti-peek Press & Hold Role Card
                    roleRevealCard(state, revealed: isHoldingReveal)
                        .gesture(
                            DragGesture(minimumDistance: 0)
                                .updating($isHoldingReveal) { _, holding, _ in
                                    if !holding {
                                        VPHaptics.medium()
                                        holding = true
                                    }
                                }
                        )

                    HStack(spacing: 10) {
                        VPSecondaryButton(title: "重播夜晚语音", systemImage: "speaker.wave.2") {
                            voiceGod.configure(baseURL: session.config.httpBaseURL, roomCode: state.roomCode)
                            voiceGod.replay(state.nightScript, cueId: 1)
                        }

                        if !alreadyConfirmed {
                            VPPrimaryButton(title: "我已确认身份", systemImage: "checkmark") {
                                session.sendGameAction("night.confirm")
                            }
                        } else {
                            VPSecondaryButton(
                                title: "已确认 (\(state.nightReadyIds.count)/\(state.players.count))",
                                systemImage: "checkmark.circle.fill",
                                tint: VPTheme.accentEmerald
                            ) {}
                        }
                    }

                    if isHost {
                        VPPrimaryButton(title: "房主：结束夜晚 · 进入白天", systemImage: "sun.max.fill") {
                            session.sendGameAction("night.finish")
                        }
                    }
                }
            }
        }
    }

    private func roleRevealCard(_ state: AvalonGameState, revealed: Bool) -> some View {
        let factionColor = state.myRole.isEvil ? VPTheme.accentEvil : VPTheme.accentGood

        return VStack(spacing: 12) {
            if revealed {
                HStack {
                    Text(state.myRole.isEvil ? "红方 · 莫德雷德阵营" : "蓝方 · 亚瑟忠臣阵营")
                        .font(VPTypography.caption(11, weight: .bold))
                        .foregroundColor(VPTheme.onAccentText)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(factionColor))
                    Spacer()
                    Text(state.myRole.englishName.uppercased())
                        .font(VPTypography.caption(10, weight: .semibold))
                        .tracking(1.2)
                        .foregroundColor(VPTheme.textSecondary)
                }

                Text(state.myRole.name)
                    .font(VPTypography.display(30, weight: .bold))
                    .foregroundColor(VPTheme.textPrimary)

                Text(state.myRole.description)
                    .font(VPTypography.body(13))
                    .foregroundColor(VPTheme.textSecondary)
                    .multilineTextAlignment(.center)
                    .lineSpacing(3)

                if let vision = state.myVision, !vision.isEmpty {
                    Divider().background(VPTheme.goldHairline)
                    VStack(alignment: .leading, spacing: 8) {
                        Text("你的夜晚视野")
                            .font(VPTypography.caption(11, weight: .semibold))
                            .foregroundColor(VPTheme.goldPrimary)
                        ForEach(vision) { hint in
                            if let target = state.player(for: hint.playerId) {
                                HStack(spacing: 8) {
                                    VPAvatarView(avatarId: target.avatarId, size: 28)
                                    Text("\(target.seat)号 · \(target.nickname)")
                                        .font(VPTypography.body(14, weight: .medium))
                                        .foregroundColor(VPTheme.textPrimary)
                                    Spacer()
                                    Text(hint.label)
                                        .font(VPTypography.caption(11, weight: .semibold))
                                        .foregroundColor(hint.tone == "evil" ? VPTheme.accentEvil : VPTheme.goldPrimary)
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 3)
                                        .background(Capsule().fill(VPTheme.bgElevated))
                                }
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    Text("你在夜晚没有特殊视野信息。")
                        .font(VPTypography.caption(12))
                        .foregroundColor(VPTheme.textTertiary)
                        .padding(.top, 4)
                }
            } else {
                Image(systemName: "hand.tap.fill")
                    .font(.system(size: 32))
                    .foregroundStyle(VPTheme.goldGradient)
                    .padding(.top, 12)
                Text("长按此处查验我的秘密身份与视野")
                    .font(VPTypography.headline(16))
                    .foregroundColor(VPTheme.goldLight)
                Text("松手立即隐藏，防止身旁好友偷看")
                    .font(VPTypography.caption(12))
                    .foregroundColor(VPTheme.textSecondary)
                    .padding(.bottom, 12)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, minHeight: 170)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(revealed ? factionColor.opacity(0.14) : VPTheme.bgElevated)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(revealed ? factionColor.opacity(0.7) : VPTheme.goldHairline, lineWidth: 1.2)
        )
    }

    // MARK: - Phase 2: Team Proposal

    private func teamProposalView(_ state: AvalonGameState) -> some View {
        let isLeader = state.leaderId == profile.id
        let required = state.currentQuest?.teamSize ?? 2

        return VPLuxuryCard(padding: 18, highlightBorder: isLeader) {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text(isLeader ? "你是本轮队长 · 请挑选 \(required) 名队员" : "等待队长挑选出征队员")
                        .font(VPTypography.headline(16))
                        .foregroundColor(isLeader ? VPTheme.goldLight : VPTheme.textPrimary)
                    Spacer()
                    if isLeader {
                        Text("\(selectedTeamIds.count)/\(required)")
                            .font(VPTypography.code(14, weight: .bold))
                            .foregroundColor(VPTheme.goldPrimary)
                    }
                }

                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                    ForEach(state.players) { player in
                        let selected = selectedTeamIds.contains(player.id)
                        Button {
                            guard isLeader else { return }
                            VPHaptics.light()
                            if selected {
                                selectedTeamIds.remove(player.id)
                            } else if selectedTeamIds.count < required {
                                selectedTeamIds.insert(player.id)
                            }
                        } label: {
                            seatSelectionTile(
                                player: player,
                                state: state,
                                isSelected: selected,
                                showCheckbox: isLeader
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }

                if isLeader {
                    VPPrimaryButton(
                        title: "确认提名这 \(required) 名队员",
                        systemImage: "checkmark.seal.fill",
                        isDisabled: selectedTeamIds.count != required
                    ) {
                        session.sendGameAction("team.propose", data: AvalonProposeTeamPayload(teamIds: Array(selectedTeamIds)))
                    }
                }
            }
        }
    }

    // MARK: - Phase 3: Team Vote

    private func teamVoteView(_ state: AvalonGameState) -> some View {
        let alreadyVoted = state.votedPlayerIds.contains(profile.id)
        let teamIds = state.proposedTeamIds ?? []

        return VPLuxuryCard(padding: 18, highlightBorder: !alreadyVoted) {
            VStack(spacing: 16) {
                HStack {
                    Text("全员公投 · 是否同意本队出发？")
                        .font(VPTypography.headline(16))
                        .foregroundColor(VPTheme.textPrimary)
                    Spacer()
                    Text("\(state.votedPlayerIds.count)/\(state.players.count) 已投")
                        .font(VPTypography.code(12, weight: .semibold))
                        .foregroundColor(VPTheme.goldPrimary)
                }

                nominatedTeamRow(state: state, teamIds: teamIds)

                if alreadyVoted {
                    VPStatusPill(text: "你已完成投票，等待其他玩家...", dotColor: VPTheme.accentEmerald)
                } else {
                    HStack(spacing: 12) {
                        voteActionCard(title: "赞成出发", subtitle: "Approve", icon: "checkmark.circle.fill", color: VPTheme.accentGood) {
                            session.sendGameAction("team.vote", data: AvalonVotePayload(approve: true))
                        }
                        voteActionCard(title: "反对组队", subtitle: "Reject", icon: "xmark.circle.fill", color: VPTheme.accentEvil) {
                            session.sendGameAction("team.vote", data: AvalonVotePayload(approve: false))
                        }
                    }
                }
            }
        }
    }

    // MARK: - Phase 4: Vote Result

    private func voteResultView(_ state: AvalonGameState) -> some View {
        let canAdvance = isHost || state.leaderId == profile.id

        return VPLuxuryCard(padding: 18, highlightBorder: true) {
            VStack(spacing: 16) {
                HStack {
                    Image(systemName: state.lastVotePassed ? "checkmark.seal.fill" : "xmark.octagon.fill")
                        .font(.system(size: 22))
                        .foregroundColor(state.lastVotePassed ? VPTheme.accentEmerald : VPTheme.accentEvil)
                    Text(state.lastVotePassed ? "投票通过 · 队伍即将出发" : "投票未通过 · 队长顺延")
                        .font(VPTypography.title(19))
                        .foregroundColor(VPTheme.textPrimary)
                    Spacer()
                }

                if let records = state.lastVoteResult {
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                        ForEach(records) { rec in
                            if let p = state.player(for: rec.playerId) {
                                HStack(spacing: 8) {
                                    VPAvatarView(avatarId: p.avatarId, size: 28)
                                    Text(p.nickname)
                                        .font(VPTypography.body(13, weight: .medium))
                                        .foregroundColor(VPTheme.textPrimary)
                                        .lineLimit(1)
                                    Spacer()
                                    Text(rec.approve ? "赞成" : "反对")
                                        .font(VPTypography.caption(11, weight: .bold))
                                        .foregroundColor(rec.approve ? VPTheme.accentGood : VPTheme.accentEvil)
                                }
                                .padding(8)
                                .background(RoundedRectangle(cornerRadius: 10).fill(VPTheme.bgElevated))
                            }
                        }
                    }
                }

                if canAdvance {
                    VPPrimaryButton(
                        title: state.lastVotePassed ? "进入任务执行阶段" : "下一位队长组队",
                        systemImage: "arrow.right"
                    ) {
                        session.sendGameAction("vote.continue")
                    }
                } else {
                    Text("等待房主或队长推进下一阶段")
                        .font(VPTypography.caption(12))
                        .foregroundColor(VPTheme.textSecondary)
                }
            }
        }
    }

    // MARK: - Phase 5: Quest Execution

    private func questExecutionView(_ state: AvalonGameState) -> some View {
        let teamIds = state.proposedTeamIds ?? []
        let onTeam = teamIds.contains(profile.id)
        let submitted = state.questSubmittedIds.contains(profile.id)

        return VPLuxuryCard(padding: 18, highlightBorder: onTeam && !submitted) {
            VStack(spacing: 16) {
                HStack {
                    Text("第 \(state.currentRound) 轮任务执行中")
                        .font(VPTypography.headline(16))
                        .foregroundColor(VPTheme.textPrimary)
                    Spacer()
                    Text("\(state.questSubmittedIds.count)/\(teamIds.count) 已出牌")
                        .font(VPTypography.code(12, weight: .semibold))
                        .foregroundColor(VPTheme.goldPrimary)
                }

                nominatedTeamRow(state: state, teamIds: teamIds)

                if onTeam {
                    if submitted {
                        VPStatusPill(text: "你已秘密打出任务牌，等待队友完成...", dotColor: VPTheme.accentEmerald)
                    } else {
                        HStack(spacing: 12) {
                            voteActionCard(title: "任务成功", subtitle: "Success", icon: "shield.fill", color: VPTheme.accentGood) {
                                session.sendGameAction("quest.submit", data: AvalonQuestSubmitPayload(success: true))
                            }

                            if state.myRole.isEvil {
                                voteActionCard(title: "破坏任务", subtitle: "Fail", icon: "flame.fill", color: VPTheme.accentEvil) {
                                    session.sendGameAction("quest.submit", data: AvalonQuestSubmitPayload(success: false))
                                }
                            } else {
                                VStack(spacing: 6) {
                                    Image(systemName: "lock.fill")
                                        .font(.system(size: 20))
                                        .foregroundColor(VPTheme.textTertiary)
                                    Text("忠臣仅可投成功")
                                        .font(VPTypography.caption(11))
                                        .foregroundColor(VPTheme.textTertiary)
                                }
                                .frame(maxWidth: .infinity)
                                .frame(height: 92)
                                .background(RoundedRectangle(cornerRadius: 16).fill(VPTheme.bgElevated.opacity(0.6)))
                            }
                        }
                    }
                } else {
                    Text("你不在本轮出征队伍中，请静候任务结果揭晓...")
                        .font(VPTypography.body(13))
                        .foregroundColor(VPTheme.textSecondary)
                        .padding(.vertical, 8)
                }
            }
        }
    }

    // MARK: - Phase 6: Quest Result

    private func questResultView(_ state: AvalonGameState) -> some View {
        let outcome = state.currentQuest
        let cards = state.lastQuestCards ?? []
        let canAdvance = isHost || state.leaderId == profile.id

        return VPLuxuryCard(padding: 20, highlightBorder: true) {
            VStack(spacing: 16) {
                Text(outcome?.status == "fail" ? "第 \(state.currentRound) 轮任务失败" : "第 \(state.currentRound) 轮任务成功")
                    .font(VPTypography.title(22))
                    .foregroundColor(outcome?.status == "fail" ? VPTheme.accentEvil : VPTheme.accentGood)

                HStack(spacing: 10) {
                    ForEach(Array(cards.enumerated()), id: \.offset) { _, isSuccess in
                        VStack(spacing: 6) {
                            Image(systemName: isSuccess ? "shield.fill" : "flame.fill")
                                .font(.system(size: 24))
                                .foregroundColor(VPTheme.onAccentText)
                            Text(isSuccess ? "成功" : "失败")
                                .font(VPTypography.caption(12, weight: .bold))
                                .foregroundColor(VPTheme.onAccentText)
                        }
                        .frame(width: 66, height: 92)
                        .background(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(isSuccess ? VPTheme.accentGood : VPTheme.accentEvil)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .strokeBorder(VPTheme.goldLight.opacity(0.45), lineWidth: 1)
                        )
                    }
                }

                if canAdvance {
                    VPPrimaryButton(title: "继续下一阶段", systemImage: "arrow.right") {
                        session.sendGameAction("quest.continue")
                    }
                } else {
                    Text("等待房主或队长推进下一阶段")
                        .font(VPTypography.caption(12))
                        .foregroundColor(VPTheme.textSecondary)
                }
            }
        }
    }

    // MARK: - Phase 7: Lady of the Lake

    private func ladyOfLakeView(_ state: AvalonGameState) -> some View {
        let isHolder = state.ladyHolderId == profile.id
        let usedIds = Set(state.ladyUsedIds ?? [])

        return VPLuxuryCard(padding: 18, highlightBorder: isHolder) {
            VStack(spacing: 16) {
                HStack {
                    Image(systemName: "drop.fill")
                        .foregroundColor(VPTheme.accentGood)
                    Text("湖中仙女 · 阵营查验")
                        .font(VPTypography.title(19))
                        .foregroundColor(VPTheme.textPrimary)
                    Spacer()
                }

                if let result = state.myLadyResult, let target = state.player(for: result.targetId) {
                    let isEvil = result.faction == "evil"
                    VStack(spacing: 10) {
                        Text("私密查验结果（仅你可见）")
                            .font(VPTypography.caption(12))
                            .foregroundColor(VPTheme.textSecondary)
                        Text("\(target.nickname) 属于")
                            .font(VPTypography.headline(16))
                            .foregroundColor(VPTheme.textPrimary)
                        Text(isEvil ? "红方 · 邪恶阵营" : "蓝方 · 正义阵营")
                            .font(VPTypography.title(24))
                            .foregroundColor(isEvil ? VPTheme.accentEvil : VPTheme.accentGood)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(16)
                    .background(RoundedRectangle(cornerRadius: 14).fill((isEvil ? VPTheme.accentEvil : VPTheme.accentGood).opacity(0.14)))

                    VPPrimaryButton(title: "记住结果并移交湖中仙女", systemImage: "arrow.right") {
                        session.sendGameAction("lady.continue")
                    }
                } else if isHolder {
                    Text("请选择一名从未持有过湖中仙女的玩家查验其阵营：")
                        .font(VPTypography.body(13))
                        .foregroundColor(VPTheme.textSecondary)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                        ForEach(state.players.filter { !usedIds.contains($0.id) }) { candidate in
                            Button {
                                VPHaptics.light()
                                selectedTargetId = candidate.id
                            } label: {
                                seatSelectionTile(
                                    player: candidate,
                                    state: state,
                                    isSelected: selectedTargetId == candidate.id,
                                    showCheckbox: true
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    VPPrimaryButton(
                        title: "私密查验该玩家阵营",
                        systemImage: "eye.fill",
                        isDisabled: selectedTargetId == nil
                    ) {
                        if let target = selectedTargetId {
                            session.sendGameAction("lady.inspect", data: AvalonTargetPayload(targetId: target))
                        }
                    }
                } else {
                    let holderName = state.ladyHolderId.flatMap { state.player(for: $0)?.nickname } ?? "持有者"
                    Text("等待 \(holderName) 使用湖中仙女进行私密查验...")
                        .font(VPTypography.body(14))
                        .foregroundColor(VPTheme.textSecondary)
                        .padding(.vertical, 12)
                }
            }
        }
    }

    // MARK: - Phase 8: Assassination

    private func assassinationView(_ state: AvalonGameState) -> some View {
        let isAssassin = state.assassinId == profile.id

        return VPLuxuryCard(padding: 18, highlightBorder: true) {
            VStack(spacing: 16) {
                HStack {
                    Image(systemName: "scope")
                        .font(.system(size: 20))
                        .foregroundColor(VPTheme.accentEvil)
                    Text("终局刺杀 · 寻找梅林")
                        .font(VPTypography.title(20))
                        .foregroundColor(VPTheme.textPrimary)
                    Spacer()
                }

                if isAssassin {
                    Text("你是刺客！精准指认真正的梅林即可逆转获胜：")
                        .font(VPTypography.body(14))
                        .foregroundColor(VPTheme.goldLight)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                        ForEach(state.players.filter { $0.id != profile.id }) { candidate in
                            Button {
                                VPHaptics.medium()
                                selectedTargetId = candidate.id
                            } label: {
                                seatSelectionTile(
                                    player: candidate,
                                    state: state,
                                    isSelected: selectedTargetId == candidate.id,
                                    showCheckbox: true
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    VPPrimaryButton(
                        title: "发动致命刺杀",
                        systemImage: "scope",
                        isDisabled: selectedTargetId == nil
                    ) {
                        if let target = selectedTargetId {
                            session.sendGameAction("assassinate", data: AvalonTargetPayload(targetId: target))
                        }
                    }
                } else {
                    let assassinName = state.assassinId.flatMap { state.player(for: $0)?.nickname } ?? "刺客"
                    Text("蓝方已完成三次任务！正在等待刺客 \(assassinName) 选择刺杀目标...")
                        .font(VPTypography.body(14))
                        .foregroundColor(VPTheme.textSecondary)
                        .padding(.vertical, 12)
                }
            }
        }
    }

    // MARK: - Phase 9: Game Over

    private func gameOverView(_ state: AvalonGameState) -> some View {
        let goodWon = state.winner == "good"
        let winColor = goodWon ? VPTheme.accentGood : VPTheme.accentEvil

        return VStack(spacing: 16) {
            VPLuxuryCard(padding: 22, highlightBorder: true) {
                VStack(spacing: 12) {
                    Image(systemName: goodWon ? "crown.fill" : "flame.fill")
                        .font(.system(size: 38))
                        .foregroundColor(winColor)
                    Text(goodWon ? "蓝方 · 正义阵营获胜" : "红方 · 邪恶阵营获胜")
                        .font(VPTypography.display(26, weight: .bold))
                        .foregroundColor(winColor)
                    if let reason = state.winReason {
                        Text(reason)
                            .font(VPTypography.body(14))
                            .foregroundColor(VPTheme.textPrimary)
                            .multilineTextAlignment(.center)
                            .lineSpacing(4)
                    }
                }
                .frame(maxWidth: .infinity)
            }

            if let revealed = state.revealedRoles {
                VPLuxuryCard(padding: 16) {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("全员身份揭晓")
                            .font(VPTypography.headline(16))
                            .foregroundColor(VPTheme.goldPrimary)

                        ForEach(revealed) { item in
                            if let p = state.player(for: item.playerId) {
                                HStack(spacing: 10) {
                                    VPAvatarView(avatarId: p.avatarId, size: 34)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text("\(p.seat)号 · \(p.nickname)")
                                            .font(VPTypography.body(14, weight: .medium))
                                            .foregroundColor(VPTheme.textPrimary)
                                        if state.assassinatedId == p.id {
                                            Text("被刺客指认")
                                                .font(VPTypography.caption(10, weight: .semibold))
                                                .foregroundColor(VPTheme.accentEvil)
                                        }
                                    }
                                    Spacer()
                                    Text(item.role.name)
                                        .font(VPTypography.caption(12, weight: .bold))
                                        .foregroundColor(VPTheme.onAccentText)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 5)
                                        .background(
                                            Capsule().fill(item.role.isEvil ? VPTheme.accentEvil : VPTheme.accentGood)
                                        )
                                }
                            }
                        }
                    }
                }
            }

            if isHost {
                VPPrimaryButton(title: "返回房间大厅", systemImage: "arrow.uturn.backward") {
                    session.returnToLobby()
                }
            } else {
                VPSecondaryButton(title: "离开房间", systemImage: "rectangle.portrait.and.arrow.right") {
                    VPHaptics.light()
                    session.leaveRoom()
                }
            }
        }
    }

    // MARK: - Shared Subviews & Sheets

    private func seatSelectionTile(player: RoomPlayer, state: AvalonGameState, isSelected: Bool, showCheckbox: Bool) -> some View {
        HStack(spacing: 8) {
            VPAvatarView(avatarId: player.avatarId, size: 34, showGoldRing: player.id == state.leaderId)
            VStack(alignment: .leading, spacing: 2) {
                Text(player.nickname)
                    .font(VPTypography.body(13, weight: .semibold))
                    .foregroundColor(VPTheme.textPrimary)
                    .lineLimit(1)
                Text("\(player.seat)号\(player.id == state.leaderId ? " · 队长" : "")")
                    .font(VPTypography.caption(10))
                    .foregroundColor(VPTheme.textSecondary)
            }
            Spacer(minLength: 0)
            if showCheckbox {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .foregroundColor(isSelected ? VPTheme.goldPrimary : VPTheme.textTertiary)
            }
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(isSelected ? VPTheme.goldPrimary.opacity(0.16) : VPTheme.bgElevated)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(isSelected ? VPTheme.goldPrimary : VPTheme.goldHairline.opacity(0.5), lineWidth: isSelected ? 1.3 : 0.7)
        )
    }

    private func nominatedTeamRow(state: AvalonGameState, teamIds: [String]) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(teamIds, id: \.self) { id in
                    if let p = state.player(for: id) {
                        HStack(spacing: 6) {
                            VPAvatarView(avatarId: p.avatarId, size: 26)
                            Text("\(p.seat)号 \(p.nickname)")
                                .font(VPTypography.caption(12, weight: .semibold))
                                .foregroundColor(VPTheme.goldLight)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(VPTheme.bgElevated))
                        .overlay(Capsule().strokeBorder(VPTheme.goldPrimary.opacity(0.45), lineWidth: 0.8))
                    }
                }
            }
        }
    }

    private func voteActionCard(title: String, subtitle: String, icon: String, color: Color, action: @escaping () -> Void) -> some View {
        Button {
            VPHaptics.medium()
            action()
        } label: {
            VStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 24))
                    .foregroundColor(VPTheme.onAccentText)
                Text(title)
                    .font(VPTypography.headline(15))
                    .foregroundColor(VPTheme.onAccentText)
                Text(subtitle)
                    .font(VPTypography.caption(10))
                    .foregroundColor(VPTheme.onAccentText.opacity(0.82))
            }
            .frame(maxWidth: .infinity)
            .frame(height: 92)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(color))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(VPTheme.goldLight.opacity(0.35), lineWidth: 0.8))
        }
    }

    private func identitySheet(_ state: AvalonGameState) -> some View {
        ZStack {
            VPBackground()
            VStack(spacing: 20) {
                HStack {
                    Text("我的私密身份卡")
                        .font(VPTypography.title(22))
                        .foregroundColor(VPTheme.textPrimary)
                    Spacer()
                    Button { showIdentitySheet = false } label: {
                        Image(systemName: "xmark")
                            .foregroundColor(VPTheme.textSecondary)
                            .frame(width: 34, height: 34)
                            .background(Circle().fill(VPTheme.bgElevated))
                    }
                }

                roleRevealCard(state, revealed: true)
                Spacer()
            }
            .padding(VPTheme.pagePadding)
        }
    }

    private func historySheet(_ state: AvalonGameState) -> some View {
        ZStack {
            VPBackground()
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Text("对局记录")
                        .font(VPTypography.title(22))
                        .foregroundColor(VPTheme.textPrimary)
                    Spacer()
                    Button { showHistorySheet = false } label: {
                        Image(systemName: "xmark")
                            .foregroundColor(VPTheme.textSecondary)
                            .frame(width: 34, height: 34)
                            .background(Circle().fill(VPTheme.bgElevated))
                    }
                }

                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(Array(state.historyLog.reversed().enumerated()), id: \.offset) { _, line in
                            Text("• \(line)")
                                .font(VPTypography.body(13))
                                .foregroundColor(VPTheme.textSecondary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(10)
                                .background(RoundedRectangle(cornerRadius: 10).fill(VPTheme.bgSurface))
                        }
                    }
                }
            }
            .padding(VPTheme.pagePadding)
        }
    }
}
