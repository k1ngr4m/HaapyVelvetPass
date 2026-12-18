import SwiftUI

struct RoomWaitingView: View {
    @ObservedObject var session: RoomSessionStore
    let profile: PlayerProfile

    @State private var showQRSheet = false
    @State private var copiedFeedback = false
    @State private var avalonConfig = AvalonGameConfig.recommended(for: 6)
    @State private var didManualEditConfig = false

    private var room: RoomState? { session.roomState }
    private var isHost: Bool { session.isHost(profileId: profile.id) }
    private var me: RoomPlayer? { session.currentPlayer(for: profile.id) }
    private var playerCount: Int { room?.players.count ?? 0 }
    private var botCount: Int { room?.players.filter(\.isBot).count ?? 0 }

    private var allGuestsReady: Bool {
        guard let room else { return false }
        return room.players.allSatisfy { $0.isHost || $0.isReady }
    }

    private var canStartGame: Bool {
        guard let room, isHost, allGuestsReady else { return false }
        return room.players.count >= room.gameMeta.minPlayers && room.players.count <= room.gameMeta.maxPlayers
    }

    var body: some View {
        ZStack {
            VPBackground()

            VStack(spacing: 0) {
                topBar
                    .padding(.horizontal, VPTheme.pagePadding)
                    .padding(.top, 10)
                    .padding(.bottom, 12)

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 18) {
                        roomCodeHeroCard
                        seatsSection
                        if isHost {
                            aiBotControlCard
                            if room?.gameId == "avalon" {
                                avalonBoardConfigCard
                            }
                        } else if let plugin = GameRegistry.shared.plugin(for: room?.gameId ?? "avalon") {
                            VPLuxuryCard(padding: 16) {
                                plugin.makeLobbyConfigPreview()
                            }
                        }
                    }
                    .padding(.horizontal, VPTheme.pagePadding)
                    .padding(.bottom, 24)
                }

                bottomActionBar
                    .padding(.horizontal, VPTheme.pagePadding)
                    .padding(.top, 12)
                    .padding(.bottom, 16)
                    .background(
                        VPTheme.bgCanvas.opacity(0.95)
                            .overlay(Divider().background(VPTheme.goldHairline), alignment: .top)
                    )
            }
        }
        .onChange(of: playerCount) { newCount in
            if !didManualEditConfig && newCount >= 5 {
                avalonConfig = AvalonGameConfig.recommended(for: newCount)
            }
        }
        .sheet(isPresented: $showQRSheet) {
            if let room {
                RoomQRCodeSheet(roomCode: room.roomCode, gameName: room.gameMeta.name)
            }
        }
    }

    // MARK: - Top Navigation

    private var topBar: some View {
        HStack {
            Button {
                VPHaptics.light()
                session.leaveRoom()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 14, weight: .semibold))
                    Text("离开")
                        .font(VPTypography.body(14, weight: .medium))
                }
                .foregroundColor(VPTheme.textSecondary)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(Capsule().fill(VPTheme.bgElevated))
            }

            Spacer()

            connectionPill
        }
    }

    private var connectionPill: some View {
        switch session.connectionStatus {
        case .connected:
            return VPStatusPill(text: "实时同步中", dotColor: VPTheme.accentEmerald)
        case .connecting, .reconnecting:
            return VPStatusPill(text: "连接中...", dotColor: VPTheme.goldPrimary)
        case .failed:
            return VPStatusPill(text: "已断开", dotColor: VPTheme.accentEvil)
        case .idle:
            return VPStatusPill(text: "未连接", dotColor: VPTheme.textTertiary)
        }
    }

    // MARK: - Room Code Hero

    private var roomCodeHeroCard: some View {
        VPLuxuryCard(padding: 20, highlightBorder: true) {
            VStack(spacing: 14) {
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(room?.gameMeta.englishName.uppercased() ?? "VELVETPASS")
                            .font(VPTypography.caption(10, weight: .semibold))
                            .tracking(1.6)
                            .foregroundColor(VPTheme.goldPrimary)
                        Text(room?.gameMeta.name ?? "加载中...")
                            .font(VPTypography.title(22))
                            .foregroundColor(VPTheme.textPrimary)
                    }
                    Spacer()
                    if let meta = room?.gameMeta {
                        Text("\(playerCount) / \(meta.maxPlayers) 人")
                            .font(VPTypography.code(14, weight: .semibold))
                            .foregroundColor(VPTheme.goldLight)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(Capsule().fill(VPTheme.bgElevated))
                    }
                }

                Divider().background(VPTheme.goldHairline)

                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("房间号（点击复制）")
                            .font(VPTypography.caption(11))
                            .foregroundColor(VPTheme.textSecondary)
                        Button {
                            guard let code = room?.roomCode else { return }
                            UIPasteboard.general.string = code
                            VPHaptics.success()
                            copiedFeedback = true
                            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                                copiedFeedback = false
                            }
                        } label: {
                            HStack(spacing: 8) {
                                Text(room?.roomCode ?? "------")
                                    .font(VPTypography.code(28, weight: .bold))
                                    .tracking(5)
                                    .foregroundStyle(VPTheme.goldGradient)
                                Image(systemName: copiedFeedback ? "checkmark.circle.fill" : "doc.on.doc")
                                    .font(.system(size: 14))
                                    .foregroundColor(copiedFeedback ? VPTheme.accentEmerald : VPTheme.goldPrimary)
                            }
                        }
                    }

                    Spacer()

                    Button {
                        VPHaptics.light()
                        showQRSheet = true
                    } label: {
                        VStack(spacing: 4) {
                            Image(systemName: "qrcode")
                                .font(.system(size: 22))
                                .foregroundColor(VPTheme.goldPrimary)
                            Text("二维码")
                                .font(VPTypography.caption(10, weight: .medium))
                                .foregroundColor(VPTheme.textSecondary)
                        }
                        .frame(width: 58, height: 58)
                        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(VPTheme.bgElevated))
                        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(VPTheme.goldHairline, lineWidth: 0.8))
                    }
                }
            }
        }
    }

    // MARK: - Player Seats Grid

    private var seatsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("在座玩家")
                    .font(VPTypography.headline(16))
                    .foregroundColor(VPTheme.textPrimary)
                Spacer()
                if let meta = room?.gameMeta {
                    Text("标准 \(meta.minPlayers)–\(meta.maxPlayers) 人 · 推荐 \(meta.recommendedMin)–\(meta.recommendedMax) 人")
                        .font(VPTypography.caption(11))
                        .foregroundColor(VPTheme.textSecondary)
                }
            }

            let players = room?.players ?? []
            let totalSlots = max(players.count, min(room?.maxPlayers ?? 10, 6))

            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                ForEach(0..<totalSlots, id: \.self) { index in
                    if index < players.count {
                        playerSeatCard(players[index])
                    } else {
                        emptySeatCard(seatNumber: index + 1)
                    }
                }
            }
        }
    }

    private func playerSeatCard(_ player: RoomPlayer) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                VPAvatarView(
                    avatarId: player.avatarId,
                    size: 40,
                    showGoldRing: player.isHost
                )
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 4) {
                        Text(player.nickname)
                            .font(VPTypography.body(14, weight: .semibold))
                            .foregroundColor(VPTheme.textPrimary)
                            .lineLimit(1)
                        if player.isHost {
                            Image(systemName: "crown.fill")
                                .font(.system(size: 11))
                                .foregroundColor(VPTheme.goldPrimary)
                        }
                    }
                    Text("\(player.seat) 号位\(player.id == profile.id ? " · 我" : (player.isBot ? " · AI" : ""))")
                        .font(VPTypography.caption(11))
                        .foregroundColor(VPTheme.textSecondary)
                }
                Spacer(minLength: 0)
            }

            HStack {
                if player.isHost {
                    statusTag(text: "房主", color: VPTheme.goldPrimary)
                } else if player.isBot {
                    statusTag(text: "AI 已就绪", color: VPTheme.accentGood)
                } else if player.isReady {
                    statusTag(text: "已准备", color: VPTheme.accentEmerald)
                } else {
                    statusTag(text: "等待准备", color: VPTheme.textSecondary)
                }

                Spacer()

                if isHost && !player.isHost {
                    Button {
                        VPHaptics.warning()
                        if player.isBot {
                            session.removeBot(id: player.id)
                        } else {
                            session.kickPlayer(id: player.id)
                        }
                    } label: {
                        Image(systemName: "xmark.circle")
                            .font(.system(size: 14))
                            .foregroundColor(VPTheme.textTertiary)
                    }
                }
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(VPTheme.bgSurface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(
                    player.isReady || player.isHost ? VPTheme.goldHairline : VPTheme.bgSubtle,
                    lineWidth: 0.9
                )
        )
    }

    private func emptySeatCard(seatNumber: Int) -> some View {
        VStack(spacing: 8) {
            Image(systemName: "person.badge.plus")
                .font(.system(size: 18))
                .foregroundColor(VPTheme.textTertiary)
            Text("等待加入 · \(seatNumber) 号位")
                .font(VPTypography.caption(11))
                .foregroundColor(VPTheme.textTertiary)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 86)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(VPTheme.bgSurface.opacity(0.45))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(style: StrokeStyle(lineWidth: 0.9, dash: [5, 4]))
                .foregroundColor(VPTheme.bgSubtle)
        )
    }

    private func statusTag(text: String, color: Color) -> some View {
        HStack(spacing: 5) {
            Circle()
                .fill(color)
                .frame(width: 6, height: 6)
            Text(text)
                .font(VPTypography.caption(11, weight: .medium))
                .foregroundColor(color)
        }
    }

    // MARK: - AI Bot Fill Card (Host)

    private var aiBotControlCard: some View {
        VPLuxuryCard(padding: 16) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Label("AI 补位玩家", systemImage: "cpu")
                        .font(VPTypography.headline(14))
                        .foregroundColor(VPTheme.goldPrimary)
                    Spacer()
                    Text("方便单机/双机测试 5–10 人局")
                        .font(VPTypography.caption(11))
                        .foregroundColor(VPTheme.textSecondary)
                }

                HStack(spacing: 10) {
                    if playerCount < (room?.gameMeta.minPlayers ?? 5) {
                        botPillButton(title: "一键补齐 5 人", icon: "sparkles", highlight: true) {
                            session.addBots(count: 0)
                        }
                    }
                    botPillButton(title: "+1 AI", icon: "plus", highlight: false) {
                        session.addBots(count: 1)
                    }
                    if botCount > 0 {
                        botPillButton(title: "移除 1 位", icon: "minus", highlight: false) {
                            session.removeBot()
                        }
                    }
                }
            }
        }
    }

    private func botPillButton(title: String, icon: String, highlight: Bool, action: @escaping () -> Void) -> some View {
        Button {
            VPHaptics.light()
            action()
        } label: {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 12, weight: .semibold))
                Text(title)
                    .font(VPTypography.caption(12, weight: .semibold))
            }
            .foregroundColor(highlight ? VPTheme.bgCanvas : VPTheme.goldLight)
            .frame(maxWidth: .infinity)
            .frame(height: 36)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(highlight ? VPTheme.goldGradient : LinearGradient(colors: [VPTheme.bgElevated, VPTheme.bgElevated], startPoint: .leading, endPoint: .trailing))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(VPTheme.goldHairline, lineWidth: highlight ? 0 : 0.8)
            )
        }
    }

    // MARK: - Avalon Role Board Config (Host)

    private var avalonBoardConfigCard: some View {
        VPLuxuryCard(padding: 16) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Label("阿瓦隆角色板子", systemImage: "shield.lefthalf.filled")
                        .font(VPTypography.headline(14))
                        .foregroundColor(VPTheme.goldPrimary)
                    Spacer()
                    Button {
                        VPHaptics.light()
                        didManualEditConfig = false
                        avalonConfig = AvalonGameConfig.recommended(for: max(playerCount, 5))
                    } label: {
                        Text("按人数推荐")
                            .font(VPTypography.caption(11, weight: .semibold))
                            .foregroundColor(VPTheme.goldLight)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Capsule().fill(VPTheme.bgElevated))
                    }
                }

                Text("默认必含：梅林（蓝）、刺客（红），其余席位自动补齐忠臣与爪牙。")
                    .font(VPTypography.caption(11))
                    .foregroundColor(VPTheme.textSecondary)

                VStack(spacing: 8) {
                    roleToggleRow(title: "派西维尔（蓝）", subtitle: "看到梅林与莫甘娜候选", isOn: $avalonConfig.includePercival)
                    roleToggleRow(title: "莫甘娜（红）", subtitle: "伪装成梅林干扰派西维尔", isOn: $avalonConfig.includeMorgana)
                    roleToggleRow(title: "莫德雷德（红）", subtitle: "梅林无法在夜晚看到你", isOn: $avalonConfig.includeMordred)
                    roleToggleRow(title: "奥伯伦（红）", subtitle: "独行坏人，不与红方互认", isOn: $avalonConfig.includeOberon)
                    Divider().background(VPTheme.goldHairline)
                    roleToggleRow(title: "湖中仙女扩展", subtitle: "第 2/3/4 轮任务后私密查验阵营（7人+推荐）", isOn: $avalonConfig.ladyOfLake)
                }
            }
        }
    }

    private func roleToggleRow(title: String, subtitle: String, isOn: Binding<Bool>) -> some View {
        Toggle(isOn: Binding(
            get: { isOn.wrappedValue },
            set: {
                didManualEditConfig = true
                isOn.wrappedValue = $0
            }
        )) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(VPTypography.body(13, weight: .medium))
                    .foregroundColor(VPTheme.textPrimary)
                Text(subtitle)
                    .font(VPTypography.caption(11))
                    .foregroundColor(VPTheme.textSecondary)
            }
        }
        .tint(VPTheme.goldPrimary)
    }

    // MARK: - Bottom Action Bar

    private var bottomActionBar: some View {
        Group {
            if isHost {
                VPPrimaryButton(
                    title: startButtonTitle,
                    systemImage: "play.fill",
                    isDisabled: !canStartGame
                ) {
                    session.startGame(config: avalonConfig, allowPreviewMode: false)
                }
            } else {
                let ready = me?.isReady ?? false
                if ready {
                    VPSecondaryButton(title: "取消准备", systemImage: "clock", tint: VPTheme.textSecondary) {
                        session.setReady(false)
                    }
                } else {
                    VPPrimaryButton(title: "我已准备", systemImage: "checkmark.circle.fill") {
                        session.setReady(true)
                    }
                }
            }
        }
    }

    private var startButtonTitle: String {
        guard let room else { return "开始游戏" }
        if !allGuestsReady { return "等待所有玩家准备..." }
        if room.players.count < room.gameMeta.minPlayers {
            return "至少需要 \(room.gameMeta.minPlayers) 人开局（可点上方一键补位 AI）"
        }
        return "开始 \(room.gameMeta.name)（\(room.players.count) 人局）"
    }
}
