package room

import (
	"encoding/json"
	"fmt"
	"log"
	"sort"
	"sync"
	"time"

	"velvetpass/server/internal/engine"
	"velvetpass/server/internal/protocol"
)

const (
	StatusWaiting = "waiting"
	StatusPlaying = "playing"
)

// ClientSink abstracts an outbound WebSocket client connection.
type ClientSink interface {
	Send(data []byte) bool
	Close()
}

type joinRequest struct {
	playerID string
	nickname string
	avatarID string
	token    string
	sink     ClientSink
	reply    chan error
}

type leaveRequest struct {
	playerID string
	sink     ClientSink
}

type clientMessage struct {
	playerID string
	env      protocol.Envelope
}

type playerSlot struct {
	info  protocol.PlayerInfo
	token string
	sink  ClientSink
}

// Hub owns all mutable state for a single room on its own goroutine.
type Hub struct {
	code      string
	createdAt int64
	registry  *engine.Registry

	mu               sync.RWMutex
	summaryCache     protocol.RoomSummaryResponse
	gameConfigCache  json.RawMessage
	onlineHumanCount int
	lastActive       time.Time
	voiceCueMap      map[int][]string
	voiceCueOrder    []int
	onNewVoiceCue    func([]string)

	status           string
	hostID           string
	hostHasJoined    bool
	game             engine.GameEngine
	maxPlayers       int
	customMaxPlayers bool
	gameConfig       json.RawMessage
	session          engine.GameSession
	players          map[string]*playerSlot
	nextSeat         int
	closed           bool
	onEmptyAt        time.Time

	joinCh    chan joinRequest
	leaveCh   chan leaveRequest
	msgCh     chan clientMessage
	stopOnce  sync.Once
	stopCh    chan string
	stoppedCh chan struct{}
	botSeq    int
}

type HubOptions struct {
	MaxPlayers       int
	CustomMaxPlayers bool
	GameConfig       json.RawMessage
	OnNewVoiceCue    func([]string)
}

func NewHub(code string, gameEngine engine.GameEngine, registry *engine.Registry, initialHostID string) *Hub {
	return NewHubWithOptions(code, gameEngine, registry, initialHostID, HubOptions{})
}

func NewHubWithOptions(code string, gameEngine engine.GameEngine, registry *engine.Registry, initialHostID string, opts HubOptions) *Hub {
	now := time.Now()
	maxPlayers := opts.MaxPlayers
	if maxPlayers <= 0 {
		maxPlayers = gameEngine.Meta().MaxPlayers
	}
	h := &Hub{
		code:             code,
		createdAt:        now.UnixMilli(),
		registry:         registry,
		lastActive:       now,
		status:           StatusWaiting,
		hostID:           initialHostID,
		game:             gameEngine,
		maxPlayers:       maxPlayers,
		customMaxPlayers: opts.CustomMaxPlayers,
		gameConfig:       opts.GameConfig,
		gameConfigCache:  opts.GameConfig,
		voiceCueMap:      make(map[int][]string),
		onNewVoiceCue:    opts.OnNewVoiceCue,
		players:          make(map[string]*playerSlot),
		nextSeat:         1,
		joinCh:           make(chan joinRequest, 16),
		leaveCh:          make(chan leaveRequest, 16),
		msgCh:            make(chan clientMessage, 64),
		stopCh:           make(chan string, 1),
		stoppedCh:        make(chan struct{}),
	}
	h.updateSummaryCache()
	go h.run()
	return h
}

func (h *Hub) GameConfig() json.RawMessage {
	h.mu.RLock()
	defer h.mu.RUnlock()
	return h.gameConfigCache
}

func (h *Hub) setGameConfig(cfg json.RawMessage) {
	h.gameConfig = cfg
	h.mu.Lock()
	h.gameConfigCache = cfg
	h.mu.Unlock()
}

func (h *Hub) OnlineHumanCount() int {
	h.mu.RLock()
	defer h.mu.RUnlock()
	return h.onlineHumanCount
}

func (h *Hub) Code() string { return h.code }

func (h *Hub) Summary() protocol.RoomSummaryResponse {
	h.mu.RLock()
	defer h.mu.RUnlock()
	return h.summaryCache
}

func (h *Hub) LastActive() time.Time {
	h.mu.RLock()
	defer h.mu.RUnlock()
	return h.lastActive
}

func (h *Hub) Join(playerID, nickname, avatarID string, sink ClientSink) error {
	return h.JoinWithToken(playerID, nickname, avatarID, "", sink)
}

func (h *Hub) JoinWithToken(playerID, nickname, avatarID, token string, sink ClientSink) error {
	reply := make(chan error, 1)
	select {
	case h.joinCh <- joinRequest{
		playerID: playerID,
		nickname: nickname,
		avatarID: avatarID,
		token:    token,
		sink:     sink,
		reply:    reply,
	}:
		select {
		case err := <-reply:
			return err
		case <-h.stoppedCh:
			return fmt.Errorf("room %s is closed", h.code)
		}
	case <-h.stoppedCh:
		return fmt.Errorf("room %s is closed", h.code)
	}
}

func (h *Hub) Leave(playerID string, sink ClientSink) {
	select {
	case h.leaveCh <- leaveRequest{playerID: playerID, sink: sink}:
	case <-h.stoppedCh:
	}
}

func (h *Hub) HandleMessage(playerID string, env protocol.Envelope) {
	select {
	case h.msgCh <- clientMessage{playerID: playerID, env: env}:
	case <-h.stoppedCh:
	}
}

func (h *Hub) Stop(reason string) {
	if reason == "" {
		reason = "room_closed"
	}
	h.stopOnce.Do(func() {
		h.stopCh <- reason
		close(h.stopCh)
	})
	<-h.stoppedCh
	log.Printf("[room %s] stopped: %s", h.code, reason)
}

func (h *Hub) run() {
	defer close(h.stoppedCh)

	botTicker := time.NewTicker(1100 * time.Millisecond)
	defer botTicker.Stop()

	for {
		select {
		case req := <-h.joinCh:
			req.reply <- h.handleJoin(req)

		case req := <-h.leaveCh:
			h.handleLeave(req)

		case msg := <-h.msgCh:
			h.handleClientMessage(msg.playerID, msg.env)

		case <-botTicker.C:
			if h.status == StatusPlaying && h.session != nil {
				if botSession, ok := h.session.(engine.BotAwareSession); ok {
					if botSession.StepBots() {
						if h.OnlineHumanCount() > 0 {
							h.touch()
						}
						h.broadcastGameStates()
					}
				}
			}

		case reason := <-h.stopCh:
			if reason == "" {
				reason = "room_closed"
			}
			h.closed = true
			h.broadcastEnvelope(protocol.TypeRoomClosed, protocol.RoomClosedPayload{Reason: reason})
			for _, p := range h.players {
				if p.sink != nil {
					p.sink.Close()
				}
			}
			return
		}
	}
}

func (h *Hub) handleJoin(req joinRequest) error {
	h.touch()

	// Reconnect existing player seamlessly into the same seat.
	if existing, ok := h.players[req.playerID]; ok {
		if existing.token != "" && req.token != existing.token {
			return fmt.Errorf("身份校验失败，无法接管该席位")
		}
		if existing.sink != nil && existing.sink != req.sink {
			existing.sink.Close()
		}
		if existing.token == "" && req.token != "" {
			existing.token = req.token
		}
		if req.nickname != "" {
			existing.info.Nickname = req.nickname
		}
		if req.avatarID != "" {
			existing.info.AvatarID = req.avatarID
		}
		existing.info.IsOnline = true
		existing.sink = req.sink
		hostChanged := h.ensureHost()
		h.updateSummaryCache()
		h.broadcastRoomState()
		if h.status == StatusPlaying && h.session != nil {
			if hostChanged {
				h.broadcastGameStates()
			} else {
				h.sendGameStateTo(existing)
			}
		}
		return nil
	}

	if h.status == StatusPlaying {
		return fmt.Errorf("游戏已开始，暂不支持中途加入")
	}

	if len(h.players) >= h.maxPlayers {
		return fmt.Errorf("房间人数已满（上限 %d 人）", h.maxPlayers)
	}

	seat := h.allocateSeat()
	isHost := h.hostID == "" || h.hostID == req.playerID
	if isHost {
		h.hostID = req.playerID
		h.hostHasJoined = true
	}

	nickname := req.nickname
	if nickname == "" {
		nickname = fmt.Sprintf("玩家%d", seat)
	}
	avatarID := req.avatarID
	if avatarID == "" {
		avatarID = "crown"
	}

	h.players[req.playerID] = &playerSlot{
		info: protocol.PlayerInfo{
			ID:       req.playerID,
			Nickname: nickname,
			AvatarID: avatarID,
			Seat:     seat,
			IsHost:   isHost,
			IsReady:  isHost, // Host is implicitly ready.
			IsOnline: true,
		},
		token: req.token,
		sink:  req.sink,
	}

	h.ensureHost()
	h.updateSummaryCache()
	h.broadcastRoomState()
	return nil
}

func (h *Hub) handleLeave(req leaveRequest) {
	slot, ok := h.players[req.playerID]
	if !ok {
		return
	}
	// Ignore stale disconnect if player already reconnected with a newer sink.
	if req.sink != nil && slot.sink != req.sink {
		return
	}

	h.touch()
	slot.sink = nil
	slot.info.IsOnline = false

	// In waiting lobby, remove offline player cleanly after disconnecting;
	// during active game, keep their seat so they can reconnect.
	if h.status == StatusWaiting {
		delete(h.players, req.playerID)
	}

	hostChanged := h.ensureHost()
	h.updateSummaryCache()
	h.broadcastRoomState()
	if hostChanged && h.status == StatusPlaying && h.session != nil {
		h.broadcastGameStates()
	}
}

func (h *Hub) handleClientMessage(playerID string, env protocol.Envelope) {
	h.touch()
	slot, ok := h.players[playerID]
	if !ok {
		return
	}

	switch env.Type {
	case protocol.TypePing:
		h.sendTo(slot, protocol.TypePong, nil)

	case protocol.TypePlayerReady:
		if h.status != StatusWaiting {
			h.sendError(slot, "invalid_state", "游戏进行中无法切换准备状态")
			return
		}
		var p protocol.PlayerReadyPayload
		if err := json.Unmarshal(env.Payload, &p); err != nil {
			h.sendError(slot, "bad_payload", "无效的准备参数")
			return
		}
		slot.info.IsReady = p.Ready
		h.broadcastRoomState()

	case protocol.TypePlayerKick:
		if playerID != h.hostID {
			h.sendError(slot, "forbidden", "仅房主可以移出玩家")
			return
		}
		if h.status != StatusWaiting {
			h.sendError(slot, "invalid_state", "游戏进行中无法移出玩家")
			return
		}
		var p protocol.PlayerKickPayload
		if err := json.Unmarshal(env.Payload, &p); err != nil {
			h.sendError(slot, "bad_payload", "无效的移出参数")
			return
		}
		if p.TargetPlayerID == h.hostID {
			h.sendError(slot, "invalid_target", "不能移出房主自己")
			return
		}
		if target, exists := h.players[p.TargetPlayerID]; exists {
			h.sendError(target, "kicked", "你已被房主请出房间")
			if target.sink != nil {
				target.sink.Close()
			}
			delete(h.players, p.TargetPlayerID)
			h.updateSummaryCache()
			h.broadcastRoomState()
		}

	case protocol.TypeBotAdd:
		if playerID != h.hostID {
			h.sendError(slot, "forbidden", "仅房主可以添加 AI 补位")
			return
		}
		if h.status != StatusWaiting {
			h.sendError(slot, "invalid_state", "游戏进行中无法添加 AI 补位")
			return
		}
		var p protocol.BotAddPayload
		if len(env.Payload) > 0 {
			_ = json.Unmarshal(env.Payload, &p)
		}
		meta := h.game.Meta()
		targetFill := meta.MinPlayers
		if h.customMaxPlayers {
			targetFill = h.maxPlayers
		}
		toAdd := p.Count
		if toAdd <= 0 {
			toAdd = targetFill - len(h.players)
			if toAdd <= 0 {
				toAdd = 1
			}
		}
		if len(h.players)+toAdd > h.maxPlayers {
			toAdd = h.maxPlayers - len(h.players)
		}
		if toAdd <= 0 {
			h.sendError(slot, "room_full", fmt.Sprintf("房间已满（上限 %d 人）", h.maxPlayers))
			return
		}
		for i := 0; i < toAdd; i++ {
			h.addBotLocked()
		}
		h.updateSummaryCache()
		h.broadcastRoomState()

	case protocol.TypeBotRemove:
		if playerID != h.hostID {
			h.sendError(slot, "forbidden", "仅房主可以移除 AI 补位")
			return
		}
		if h.status != StatusWaiting {
			h.sendError(slot, "invalid_state", "游戏进行中无法移除 AI 补位")
			return
		}
		var p protocol.BotRemovePayload
		if len(env.Payload) > 0 {
			_ = json.Unmarshal(env.Payload, &p)
		}
		if p.BotID != "" {
			if target, exists := h.players[p.BotID]; exists && target.info.IsBot {
				delete(h.players, p.BotID)
			}
		} else {
			// Remove the highest-seat bot.
			players := h.sortedPlayers()
			for i := len(players) - 1; i >= 0; i-- {
				if players[i].IsBot {
					delete(h.players, players[i].ID)
					break
				}
			}
		}
		h.updateSummaryCache()
		h.broadcastRoomState()

	case protocol.TypeRoomConfig:
		if playerID != h.hostID {
			h.sendError(slot, "forbidden", "仅房主可以修改房间配置")
			return
		}
		if h.status != StatusWaiting {
			h.sendError(slot, "invalid_state", "游戏进行中无法修改房间配置")
			return
		}
		var p protocol.RoomConfigPayload
		if err := json.Unmarshal(env.Payload, &p); err != nil {
			h.sendError(slot, "bad_payload", "无效的房间配置参数")
			return
		}
		meta := h.game.Meta()
		newMax := h.maxPlayers
		newCustomMax := h.customMaxPlayers
		if p.MaxPlayers > 0 {
			if p.MaxPlayers < meta.MinPlayers || p.MaxPlayers > meta.MaxPlayers {
				h.sendError(slot, "invalid_config", fmt.Sprintf("%s 房间人数需在 %d–%d 人之间", meta.Name, meta.MinPlayers, meta.MaxPlayers))
				return
			}
			if p.MaxPlayers < len(h.players) {
				h.sendError(slot, "invalid_config", fmt.Sprintf("当前已有 %d 位玩家在座，房间人数不能小于在座人数", len(h.players)))
				return
			}
			newMax = p.MaxPlayers
			newCustomMax = true
		}
		newCfg := h.gameConfig
		if len(p.GameConfig) > 0 && string(p.GameConfig) != "null" {
			if validator, ok := h.game.(engine.ConfigValidator); ok {
				validated, err := validator.ValidateConfig(newMax, p.GameConfig)
				if err != nil {
					h.sendError(slot, "invalid_config", err.Error())
					return
				}
				newCfg = validated
			} else {
				newCfg = p.GameConfig
			}
		} else if newMax != h.maxPlayers {
			if validator, ok := h.game.(engine.ConfigValidator); ok {
				if len(newCfg) > 0 && string(newCfg) != "null" {
					if validated, err := validator.ValidateConfig(newMax, newCfg); err == nil {
						newCfg = validated
					} else if defCfg, defErr := validator.ValidateConfig(newMax, nil); defErr == nil {
						newCfg = defCfg
					} else {
						newCfg = nil
					}
				} else if defCfg, defErr := validator.ValidateConfig(newMax, nil); defErr == nil {
					newCfg = defCfg
				}
			}
		}
		h.maxPlayers = newMax
		h.customMaxPlayers = newCustomMax
		h.setGameConfig(newCfg)
		h.updateSummaryCache()
		h.broadcastRoomState()

	case protocol.TypeGameSelect:
		if playerID != h.hostID {
			h.sendError(slot, "forbidden", "仅房主可以切换游戏")
			return
		}
		if h.status != StatusWaiting {
			h.sendError(slot, "invalid_state", "游戏进行中无法切换游戏")
			return
		}
		var p protocol.GameSelectPayload
		if err := json.Unmarshal(env.Payload, &p); err != nil {
			h.sendError(slot, "bad_payload", "无效的游戏选择参数")
			return
		}
		newGame, exists := h.registry.Get(p.GameID)
		if !exists {
			h.sendError(slot, "game_not_found", "未找到该游戏模块")
			return
		}
		h.game = newGame
		h.maxPlayers = newGame.Meta().MaxPlayers
		h.customMaxPlayers = false
		h.setGameConfig(nil)
		h.updateSummaryCache()
		h.broadcastRoomState()

	case protocol.TypeGameStart:
		if playerID != h.hostID {
			h.sendError(slot, "forbidden", "仅房主可以开始游戏")
			return
		}
		isRematch := false
		if h.status != StatusWaiting {
			if fs, ok := h.session.(engine.FinishAwareSession); ok && fs.IsFinished() {
				isRematch = true
			} else {
				h.sendError(slot, "invalid_state", "游戏已经开始")
				return
			}
		}
		var p protocol.GameStartPayload
		if len(env.Payload) > 0 {
			_ = json.Unmarshal(env.Payload, &p)
		}

		meta := h.game.Meta()
		players := h.sortedPlayers()
		if isRematch {
			active := make([]protocol.PlayerInfo, 0, len(players))
			for _, pl := range players {
				if !pl.IsOnline && !pl.IsBot {
					continue
				}
				active = append(active, pl)
			}
			players = active
		}
		if !p.AllowPreviewMode && len(players) < meta.MinPlayers {
			h.sendError(slot, "not_enough_players", fmt.Sprintf("%s 至少需要 %d 位玩家（当前 %d 人）", meta.Name, meta.MinPlayers, len(players)))
			return
		}
		if !isRematch {
			for _, pl := range players {
				if !pl.IsHost && !pl.IsReady {
					h.sendError(slot, "players_not_ready", fmt.Sprintf("玩家 %s 尚未准备", pl.Nickname))
					return
				}
			}
		}

		startConfig := p.Config
		usingRoomConfig := false
		if len(startConfig) == 0 || string(startConfig) == "null" {
			startConfig = h.gameConfig
			usingRoomConfig = true
		}
		if usingRoomConfig && len(startConfig) > 0 && string(startConfig) != "null" {
			if validator, ok := h.game.(engine.ConfigValidator); ok {
				if _, err := validator.ValidateConfig(len(players), startConfig); err != nil {
					if defCfg, defErr := validator.ValidateConfig(len(players), nil); defErr == nil {
						startConfig = defCfg
						h.setGameConfig(defCfg)
					} else {
						startConfig = nil
					}
				}
			}
		}
		sess, err := h.game.NewSession(h.code, players, startConfig)
		if err != nil {
			h.sendError(slot, "start_failed", err.Error())
			return
		}
		if isRematch {
			for id, pl := range h.players {
				if !pl.info.IsOnline && !pl.info.IsBot {
					delete(h.players, id)
					continue
				}
				pl.info.IsReady = true
			}
			h.ensureHost()
		}
		h.session = sess
		h.resetVoiceCueCache()
		h.status = StatusPlaying
		h.updateSummaryCache()
		h.broadcastRoomState()
		h.broadcastGameStates()

	case protocol.TypeGameReturnLobby:
		if playerID != h.hostID {
			h.sendError(slot, "forbidden", "仅房主可以结束当前对局并返回大厅")
			return
		}
		h.session = nil
		h.resetVoiceCueCache()
		h.status = StatusWaiting
		for id, pl := range h.players {
			if !pl.info.IsOnline && !pl.info.IsBot {
				delete(h.players, id)
				continue
			}
			pl.info.IsReady = pl.info.IsHost || pl.info.IsBot
		}
		h.ensureHost()
		h.updateSummaryCache()
		h.broadcastRoomState()

	case protocol.TypeGameAction:
		if h.status != StatusPlaying || h.session == nil {
			h.sendError(slot, "not_playing", "当前不在对局中")
			return
		}
		var p protocol.GameActionPayload
		if err := json.Unmarshal(env.Payload, &p); err != nil {
			h.sendError(slot, "bad_payload", "无效的游戏操作参数")
			return
		}
		if err := h.session.HandleAction(playerID, p.Action, p.Data); err != nil {
			h.sendError(slot, "action_rejected", err.Error())
			return
		}
		h.broadcastGameStates()

	default:
		h.sendError(slot, "unknown_type", fmt.Sprintf("未知消息类型: %s", env.Type))
	}
}

func (h *Hub) allocateSeat() int {
	used := make(map[int]bool, len(h.players))
	for _, p := range h.players {
		used[p.info.Seat] = true
	}
	for s := 1; s <= 16; s++ {
		if !used[s] {
			return s
		}
	}
	h.nextSeat++
	return h.nextSeat
}

func (h *Hub) ensureHost() bool {
	prevHost := h.hostID
	if slot, ok := h.players[h.hostID]; ok && slot.info.IsOnline && !slot.info.IsBot {
		for _, p := range h.players {
			p.info.IsHost = (p.info.ID == h.hostID)
		}
		return false
	}
	// If a designated creator hasn't connected yet in waiting lobby, don't let
	// an early-arriving guest immediately steal host ownership.
	if h.status == StatusWaiting && h.hostID != "" && !h.hostHasJoined {
		for _, p := range h.players {
			p.info.IsHost = false
		}
		return false
	}
	// Transfer host to lowest-seat online human player.
	players := h.sortedPlayers()
	newHost := ""
	for _, p := range players {
		if p.IsOnline && !p.IsBot {
			newHost = p.ID
			break
		}
	}
	if newHost == "" {
		for _, p := range players {
			if !p.IsBot {
				newHost = p.ID
				break
			}
		}
	}
	h.hostID = newHost
	for _, p := range h.players {
		p.info.IsHost = (p.info.ID == h.hostID)
		if p.info.IsHost {
			p.info.IsReady = true
		}
	}
	if h.hostID != prevHost && h.session != nil {
		if hostAware, ok := h.session.(engine.HostAwareSession); ok {
			hostAware.SetHost(h.hostID)
		}
	}
	return h.hostID != prevHost
}

var botNames = []string{
	"AI·兰斯洛特", "AI·高文", "AI·加拉哈德", "AI·特里斯坦",
	"AI·贝狄威尔", "AI·凯爵士", "AI·帕拉米德", "AI·鲍斯", "AI·加雷斯",
}

var botAvatars = []string{
	"shield", "moon", "flame", "spade", "diamond", "eye", "bolt", "leaf", "wand",
}

func (h *Hub) addBotLocked() {
	h.botSeq++
	seat := h.allocateSeat()
	idx := (h.botSeq - 1) % len(botNames)
	botID := fmt.Sprintf("bot-%d-%d", time.Now().UnixNano()%100000, h.botSeq)
	h.players[botID] = &playerSlot{
		info: protocol.PlayerInfo{
			ID:       botID,
			Nickname: botNames[idx],
			AvatarID: botAvatars[idx],
			Seat:     seat,
			IsHost:   false,
			IsReady:  true,
			IsOnline: true,
			IsBot:    true,
		},
		sink: nil,
	}
}

func (h *Hub) sortedPlayers() []protocol.PlayerInfo {
	list := make([]protocol.PlayerInfo, 0, len(h.players))
	for _, slot := range h.players {
		list = append(list, slot.info)
	}
	sort.Slice(list, func(i, j int) bool {
		return list[i].Seat < list[j].Seat
	})
	return list
}

func (h *Hub) updateSummaryCache() {
	meta := h.game.Meta()
	humanCount := 0
	onlineHumanCount := 0
	for _, p := range h.players {
		if !p.info.IsBot {
			humanCount++
			if p.info.IsOnline {
				onlineHumanCount++
			}
		}
	}
	h.mu.Lock()
	h.onlineHumanCount = onlineHumanCount
	h.summaryCache = protocol.RoomSummaryResponse{
		RoomCode:    h.code,
		Status:      h.status,
		GameID:      meta.ID,
		GameMeta:    meta,
		PlayerCount: humanCount,
		MaxPlayers:  h.maxPlayers,
	}
	h.mu.Unlock()
}

func (h *Hub) touch() {
	h.mu.Lock()
	h.lastActive = time.Now()
	h.mu.Unlock()
}

func (h *Hub) broadcastRoomState() {
	meta := h.game.Meta()
	payload := protocol.RoomStatePayload{
		RoomCode:   h.code,
		Status:     h.status,
		HostID:     h.hostID,
		GameID:     meta.ID,
		GameMeta:   meta,
		MaxPlayers: h.maxPlayers,
		GameConfig: h.gameConfig,
		Players:    h.sortedPlayers(),
		CreatedAt:  h.createdAt,
	}
	h.broadcastEnvelope(protocol.TypeRoomState, payload)
}

func (h *Hub) broadcastGameStates() {
	if h.session == nil {
		return
	}
	h.syncVoiceCueCache()
	for _, slot := range h.players {
		h.sendGameStateTo(slot)
	}
}

func (h *Hub) resetVoiceCueCache() {
	h.mu.Lock()
	h.voiceCueMap = make(map[int][]string)
	h.voiceCueOrder = nil
	h.mu.Unlock()
}

func (h *Hub) syncVoiceCueCache() {
	vcs, ok := h.session.(engine.VoiceCueSession)
	if !ok {
		return
	}
	cueID, lines := vcs.CurrentVoiceCue()
	if cueID <= 0 || len(lines) == 0 {
		return
	}
	isNew := false
	h.mu.Lock()
	if _, exists := h.voiceCueMap[cueID]; !exists {
		isNew = true
		cp := make([]string, len(lines))
		copy(cp, lines)
		h.voiceCueMap[cueID] = cp
		h.voiceCueOrder = append(h.voiceCueOrder, cueID)
		// Keep cueID == 1 (initial/night narration script) plus up to 16 recent cues for replay.
		for len(h.voiceCueOrder) > 16 {
			evictIdx := 0
			if h.voiceCueOrder[0] == 1 && len(h.voiceCueOrder) > 1 {
				evictIdx = 1
			}
			evictID := h.voiceCueOrder[evictIdx]
			h.voiceCueOrder = append(h.voiceCueOrder[:evictIdx], h.voiceCueOrder[evictIdx+1:]...)
			delete(h.voiceCueMap, evictID)
		}
	}
	cb := h.onNewVoiceCue
	h.mu.Unlock()

	if isNew && cb != nil {
		cb(lines)
	}
}

// VoiceCueLine returns the exact server-generated speech line for a room's cueID and lineIndex.
func (h *Hub) VoiceCueLine(cueID, lineIndex int) (string, bool) {
	if cueID <= 0 || lineIndex < 0 {
		return "", false
	}
	h.mu.RLock()
	defer h.mu.RUnlock()
	lines, ok := h.voiceCueMap[cueID]
	if !ok || lineIndex >= len(lines) {
		return "", false
	}
	return lines[lineIndex], true
}

func (h *Hub) sendGameStateTo(slot *playerSlot) {
	if h.session == nil || slot.sink == nil {
		return
	}
	raw, err := h.session.StateForPlayer(slot.info.ID)
	if err != nil {
		log.Printf("[room %s] StateForPlayer error: %v", h.code, err)
		return
	}
	env := protocol.Envelope{
		Type:    protocol.TypeGameState,
		Payload: raw,
		Ts:      time.Now().UnixMilli(),
	}
	b, err := json.Marshal(env)
	if err != nil {
		return
	}
	slot.sink.Send(b)
}

func (h *Hub) broadcastEnvelope(msgType string, payload any) {
	env, err := protocol.NewEnvelope(msgType, payload)
	if err != nil {
		return
	}
	b, err := json.Marshal(env)
	if err != nil {
		return
	}
	for _, slot := range h.players {
		if slot.sink != nil {
			slot.sink.Send(b)
		}
	}
}

func (h *Hub) sendTo(slot *playerSlot, msgType string, payload any) {
	if slot.sink == nil {
		return
	}
	env, err := protocol.NewEnvelope(msgType, payload)
	if err != nil {
		return
	}
	b, err := json.Marshal(env)
	if err != nil {
		return
	}
	slot.sink.Send(b)
}

func (h *Hub) sendError(slot *playerSlot, code, message string) {
	h.sendTo(slot, protocol.TypeError, protocol.ErrorPayload{
		Code:    code,
		Message: message,
	})
}
