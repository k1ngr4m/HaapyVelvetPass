package foolkiller

import (
	crand "crypto/rand"
	"encoding/binary"
	"encoding/json"
	"fmt"
	"math/rand"
	"sort"
	"sync"
	"time"

	"velvetpass/server/internal/engine"
	"velvetpass/server/internal/protocol"
)

func newCryptoSeededRand() *rand.Rand {
	var b [8]byte
	if _, err := crand.Read(b[:]); err == nil {
		return rand.New(rand.NewSource(int64(binary.LittleEndian.Uint64(b[:]))))
	}
	return rand.New(rand.NewSource(time.Now().UnixNano()))
}

const GameID = "fool_killer"

// Phases of the Fool Killer state machine.
const (
	PhaseBriefing = "briefing"
	PhaseMission  = "mission"
	PhaseBossPick = "boss_pick"
	PhaseVoting   = "voting"
	PhaseGameOver = "game_over"
)

// Actions accepted from clients.
const (
	ActionBriefingConfirm  = "briefing.confirm"
	ActionBriefingFinish   = "briefing.finish"
	ActionMissionShoot     = "mission.shoot"
	ActionBossSelectTarget = "boss.select_target"
	ActionVoteSubmit       = "vote.submit"
	ActionVoteForceFinish  = "vote.force_finish"
)

// Elimination reasons.
const (
	ElimAssassinated = "assassinated"
	ElimFriendlyFire = "friendly_fire"
	ElimVotedOut     = "voted_out"
)

type Engine struct{}

func NewEngine() *Engine { return &Engine{} }

func (e *Engine) ID() string { return GameID }

func (e *Engine) Meta() protocol.GameMeta {
	return protocol.GameMeta{
		ID:             GameID,
		Name:           "笨蛋杀手",
		EnglishName:    "Fool Killer",
		Tagline:        "双盲接头 · 4发子弹 · 3杀投票抓老板",
		MinPlayers:     MinPlayers,
		MaxPlayers:     MaxPlayers,
		RecommendedMin: 6,
		RecommendedMax: 8,
		DurationText:   "10–20 分钟",
		Status:         "playable",
	}
}

func (e *Engine) ValidateConfig(playerCount int, rawConfig json.RawMessage) (json.RawMessage, error) {
	cfg := DefaultConfigForCount(playerCount)
	if len(rawConfig) > 0 && string(rawConfig) != "null" {
		var parsed GameConfig
		if err := json.Unmarshal(rawConfig, &parsed); err != nil {
			return nil, fmt.Errorf("笨蛋杀手房间配置格式无效")
		}
		cfg = parsed
	}
	norm, err := NormalizeAndValidateConfig(playerCount, cfg)
	if err != nil {
		return nil, err
	}
	return json.Marshal(norm)
}

func (e *Engine) NewSession(roomCode string, players []protocol.PlayerInfo, rawConfig json.RawMessage) (engine.GameSession, error) {
	cfg := DefaultConfigForCount(len(players))
	if len(rawConfig) > 0 && string(rawConfig) != "null" {
		var parsed GameConfig
		if err := json.Unmarshal(rawConfig, &parsed); err != nil {
			return nil, fmt.Errorf("笨蛋杀手房间配置格式无效")
		}
		cfg = parsed
	}
	norm, err := NormalizeAndValidateConfig(len(players), cfg)
	if err != nil {
		return nil, err
	}

	rng := newCryptoSeededRand()

	copied := make([]protocol.PlayerInfo, len(players))
	copy(copied, players)
	sort.Slice(copied, func(i, j int) bool { return copied[i].Seat < copied[j].Seat })

	hasBots := false
	playerExists := make(map[string]bool, len(copied))
	for _, p := range copied {
		playerExists[p.ID] = true
		if p.IsBot {
			hasBots = true
		}
	}

	// Debug role assignment is strictly limited to sessions containing AI bots.
	if !hasBots {
		norm.DebugBossID = ""
		norm.DebugKillerID = ""
	}
	if !playerExists[norm.DebugBossID] {
		norm.DebugBossID = ""
	}
	if !playerExists[norm.DebugKillerID] || norm.DebugKillerID == norm.DebugBossID {
		norm.DebugKillerID = ""
	}

	roles := make(map[string]RoleID, len(copied))
	playerMap := make(map[string]protocol.PlayerInfo, len(copied))
	alive := make(map[string]bool, len(copied))
	bossID := ""
	killerID := ""
	civilians := make([]string, 0, len(copied)-2)

	if norm.DebugBossID != "" || norm.DebugKillerID != "" {
		if norm.DebugBossID != "" {
			roles[norm.DebugBossID] = RoleBoss
			bossID = norm.DebugBossID
		}
		if norm.DebugKillerID != "" {
			roles[norm.DebugKillerID] = RoleKiller
			killerID = norm.DebugKillerID
		}
		unassigned := make([]string, 0, len(copied))
		for _, p := range copied {
			if _, assigned := roles[p.ID]; !assigned {
				unassigned = append(unassigned, p.ID)
			}
		}
		rng.Shuffle(len(unassigned), func(i, j int) {
			unassigned[i], unassigned[j] = unassigned[j], unassigned[i]
		})
		idx := 0
		if bossID == "" {
			bossID = unassigned[idx]
			roles[bossID] = RoleBoss
			idx++
		}
		if killerID == "" {
			killerID = unassigned[idx]
			roles[killerID] = RoleKiller
			idx++
		}
		for ; idx < len(unassigned); idx++ {
			roles[unassigned[idx]] = RoleCivilian
		}
		for _, p := range copied {
			playerMap[p.ID] = p
			alive[p.ID] = true
			if roles[p.ID] == RoleCivilian {
				civilians = append(civilians, p.ID)
			}
		}
	} else {
		deck, err := BuildRoleDeck(len(copied), norm, rng)
		if err != nil {
			return nil, err
		}
		for i, p := range copied {
			roles[p.ID] = deck[i]
			playerMap[p.ID] = p
			alive[p.ID] = true
			switch deck[i] {
			case RoleBoss:
				bossID = p.ID
			case RoleKiller:
				killerID = p.ID
			default:
				civilians = append(civilians, p.ID)
			}
		}
	}

	signal := PickRandomSignal(rng)
	initialTarget := civilians[rng.Intn(len(civilians))]
	nowMs := time.Now().UnixMilli()

	s := &Session{
		roomCode:         roomCode,
		config:           norm,
		players:          copied,
		playerMap:        playerMap,
		roles:            roles,
		bossID:           bossID,
		killerID:         killerID,
		alive:            alive,
		elimReason:       make(map[string]string),
		signal:           signal,
		currentTargetID:  initialTarget,
		phase:            PhaseBriefing,
		currentRound:     1,
		phaseStartedAt:   nowMs,
		briefingUnlockAt: nowMs + int64(BriefingLockSeconds)*1000,
		bulletsLeft:      norm.TotalBullets,
		successfulKills:  0,
		briefingReady:    make(map[string]bool),
		votes:            make(map[string]string),
		shotHistory:      make([]ShotOutcome, 0),
		historyLog:       make([]string, 0),
		rng:              rng,
		nowFunc:          time.Now,
		startedAt:        nowMs,
	}

	for _, p := range copied {
		if p.IsBot {
			s.briefingReady[p.ID] = true
		}
	}

	s.setVoiceCue(
		"欢迎来到笨蛋杀手。请各位玩家暗中查看手机上的身份卡片，5 秒后方可点击我已确认。老板请记住接头动作与首个目标，杀手请记住接头动作。",
		[]string{
			"欢迎来到笨蛋杀手。",
			"请各位玩家暗中查看身份卡片，5 秒后方可点击我已确认。",
			"老板请记住接头动作与首个击杀目标，杀手请记住接头动作。",
		},
	)
	s.appendLog("游戏开始！正在发牌与下发接头动作，全员强制查看 5 秒后方可确认。")
	return s, nil
}

type VoiceCue struct {
	ID       int      `json:"id"`
	Text     string   `json:"text"`
	Sequence []string `json:"sequence,omitempty"`
}

type PlayerStatus struct {
	ID         string `json:"id"`
	Nickname   string `json:"nickname"`
	AvatarID   string `json:"avatarId"`
	Seat       int    `json:"seat"`
	IsHost     bool   `json:"isHost"`
	IsBot      bool   `json:"isBot"`
	Alive      bool   `json:"alive"`
	ElimReason string `json:"elimReason,omitempty"`
}

type ShotOutcome struct {
	Round        int    `json:"round"`
	Hit          bool   `json:"hit"`
	FriendlyFire bool   `json:"friendlyFire"`
	EliminatedID string `json:"eliminatedId,omitempty"`
	BulletsLeft  int    `json:"bulletsLeft"`
	TotalKills   int    `json:"totalKills"`
	Summary      string `json:"summary"`
}

type VoteRecord struct {
	VoterID  string `json:"voterId"`
	TargetID string `json:"targetId"` // "" means abstain
}

type VoteOutcome struct {
	Records      []VoteRecord   `json:"records"`
	Tally        map[string]int `json:"tally"`
	AbstainCount int            `json:"abstainCount"`
	IsTie        bool           `json:"isTie"`
	EliminatedID string         `json:"eliminatedId,omitempty"`
	BossCaught   bool           `json:"bossCaught"`
	Summary      string         `json:"summary"`
}

type RevealedRole struct {
	PlayerID string   `json:"playerId"`
	Role     RoleInfo `json:"role"`
}

// PrivateInfo holds strictly player-scoped secret info.
type PrivateInfo struct {
	Role                RoleInfo      `json:"role"`
	SecretSignal        *SecretSignal `json:"secretSignal,omitempty"`
	CurrentTargetID     string        `json:"currentTargetId,omitempty"`     // Boss only
	SelectableTargetIDs []string      `json:"selectableTargetIds,omitempty"` // Boss only: alive civilians
	CanVote             bool          `json:"canVote"`
	HasVoted            bool          `json:"hasVoted"`
	MyVoteTarget        string        `json:"myVoteTarget,omitempty"`
}

type PlayerScopedState struct {
	GameID           string         `json:"gameId"`
	RoomCode         string         `json:"roomCode"`
	Phase            string         `json:"phase"`
	CurrentRound     int            `json:"currentRound"`
	ServerNow        int64          `json:"serverNow"`
	PhaseStartedAt   int64          `json:"phaseStartedAt"`
	BriefingUnlockAt int64          `json:"briefingUnlockAt"`
	WakeUpAt         int64          `json:"wakeUpAt,omitempty"`
	Config           GameConfig     `json:"config"`
	Players          []PlayerStatus `json:"players"`
	AliveCount       int            `json:"aliveCount"`
	BulletsLeft      int            `json:"bulletsLeft"`
	TotalBullets     int            `json:"totalBullets"`
	SuccessfulKills  int            `json:"successfulKills"`
	TargetKills      int            `json:"targetKills"`
	MyPrivate        PrivateInfo    `json:"myPrivate"`
	BriefingReadyIDs []string       `json:"briefingReadyIds"`
	VotedPlayerIDs   []string       `json:"votedPlayerIds"`
	LastShotOutcome  *ShotOutcome   `json:"lastShotOutcome,omitempty"`
	ShotHistory      []ShotOutcome  `json:"shotHistory"`
	VoteOutcome      *VoteOutcome   `json:"voteOutcome,omitempty"`
	Winner           Faction        `json:"winner,omitempty"`
	WinReason        string         `json:"winReason,omitempty"`
	FriendlyFireEnd  bool           `json:"friendlyFireEnd,omitempty"`
	RevealedSignal   *SecretSignal  `json:"revealedSignal,omitempty"`
	RevealedRoles    []RevealedRole `json:"revealedRoles,omitempty"`
	VoiceCue         VoiceCue       `json:"voiceCue"`
	HistoryLog       []string       `json:"historyLog"`
}

type Session struct {
	mu sync.Mutex

	roomCode  string
	config    GameConfig
	players   []protocol.PlayerInfo
	playerMap map[string]protocol.PlayerInfo
	roles     map[string]RoleID
	bossID    string
	killerID  string

	alive      map[string]bool
	elimReason map[string]string
	signal     SecretSignal

	currentTargetID  string
	phase            string
	currentRound     int
	phaseStartedAt   int64
	briefingUnlockAt int64
	wakeUpAt         int64

	bulletsLeft     int
	successfulKills int

	briefingReady map[string]bool
	votes         map[string]string

	lastShotOutcome *ShotOutcome
	shotHistory     []ShotOutcome
	voteOutcome     *VoteOutcome

	winner          Faction
	winReason       string
	friendlyFireEnd bool

	voiceCue   VoiceCue
	historyLog []string

	rng       *rand.Rand
	nowFunc   func() time.Time
	startedAt int64
}

func (s *Session) GameID() string { return GameID }

func (s *Session) IsFinished() bool {
	s.mu.Lock()
	defer s.mu.Unlock()
	return s.phase == PhaseGameOver
}

func (s *Session) SetHost(playerID string) {
	s.mu.Lock()
	defer s.mu.Unlock()
	for i := range s.players {
		s.players[i].IsHost = (s.players[i].ID == playerID)
		s.playerMap[s.players[i].ID] = s.players[i]
	}
}

func (s *Session) nowMs() int64 {
	if s.nowFunc != nil {
		return s.nowFunc().UnixMilli()
	}
	return time.Now().UnixMilli()
}

func (s *Session) setVoiceCue(text string, sequence []string) {
	s.voiceCue = VoiceCue{
		ID:       s.voiceCue.ID + 1,
		Text:     text,
		Sequence: sequence,
	}
}

func (s *Session) CurrentVoiceCue() (int, []string) {
	s.mu.Lock()
	defer s.mu.Unlock()
	if s.voiceCue.ID <= 0 {
		return 0, nil
	}
	if len(s.voiceCue.Sequence) > 0 {
		out := make([]string, len(s.voiceCue.Sequence))
		copy(out, s.voiceCue.Sequence)
		return s.voiceCue.ID, out
	}
	if s.voiceCue.Text != "" {
		return s.voiceCue.ID, []string{s.voiceCue.Text}
	}
	return 0, nil
}

func (s *Session) appendLog(entry string) {
	s.historyLog = append(s.historyLog, entry)
	if len(s.historyLog) > 60 {
		s.historyLog = s.historyLog[len(s.historyLog)-60:]
	}
}

func (s *Session) isHost(playerID string) bool {
	p, ok := s.playerMap[playerID]
	return ok && p.IsHost
}

func (s *Session) playerLabel(playerID string) string {
	p, ok := s.playerMap[playerID]
	if !ok {
		return playerID
	}
	return fmt.Sprintf("%d号 %s", p.Seat, p.Nickname)
}

func (s *Session) alivePlayerIDs() []string {
	out := make([]string, 0, len(s.players))
	for _, p := range s.players {
		if s.alive[p.ID] {
			out = append(out, p.ID)
		}
	}
	return out
}

func (s *Session) HandleAction(playerID string, action string, data json.RawMessage) error {
	s.mu.Lock()
	defer s.mu.Unlock()

	if _, ok := s.playerMap[playerID]; !ok {
		return fmt.Errorf("玩家不在当前对局中")
	}

	switch action {
	case ActionBriefingConfirm:
		return s.handleBriefingConfirmLocked(playerID)
	case ActionBriefingFinish:
		return s.handleBriefingFinishLocked(playerID)
	case ActionMissionShoot:
		return s.handleMissionShootLocked(playerID, data)
	case ActionBossSelectTarget:
		return s.handleBossSelectTargetLocked(playerID, data)
	case ActionVoteSubmit:
		return s.handleVoteSubmitLocked(playerID, data)
	case ActionVoteForceFinish:
		return s.handleVoteForceFinishLocked(playerID)
	default:
		return fmt.Errorf("未知的游戏操作：%s", action)
	}
}

func (s *Session) handleBriefingConfirmLocked(playerID string) error {
	if s.phase != PhaseBriefing {
		return fmt.Errorf("当前不在身份确认阶段")
	}
	if s.nowMs() < s.briefingUnlockAt {
		remSec := (s.briefingUnlockAt - s.nowMs() + 999) / 1000
		return fmt.Errorf("请仔细查看身份，还需等待 %d 秒后才能确认", remSec)
	}
	s.briefingReady[playerID] = true
	if len(s.briefingReady) >= len(s.players) {
		s.enterMissionLocked(false)
	}
	return nil
}

func (s *Session) handleBriefingFinishLocked(playerID string) error {
	if s.phase != PhaseBriefing {
		return fmt.Errorf("当前不在身份确认阶段")
	}
	if !s.isHost(playerID) {
		return fmt.Errorf("仅房主可以跳过未确认玩家并开始任务")
	}
	if s.nowMs() < s.briefingUnlockAt {
		remSec := (s.briefingUnlockAt - s.nowMs() + 999) / 1000
		return fmt.Errorf("强制看牌倒计时尚未结束，还需等待 %d 秒", remSec)
	}
	s.enterMissionLocked(false)
	return nil
}

func (s *Session) enterMissionLocked(fromBossPick bool) {
	now := s.nowMs()
	s.phase = PhaseMission
	s.phaseStartedAt = now
	if fromBossPick {
		s.currentRound++
		s.wakeUpAt = now + WakeUpDelayMs
		s.setVoiceCue(
			fmt.Sprintf("老板已确认目标，请老板闭眼收好手机。请所有玩家睁眼，继续第 %d 轮任务！", s.currentRound),
			[]string{
				"老板已确认目标，请老板闭眼收好手机。",
				"请所有玩家睁眼，继续任务！",
			},
		)
		s.appendLog(fmt.Sprintf("老板已指定第 %d 轮目标，天亮请睁眼，继续任务。", s.currentRound))
	} else {
		s.wakeUpAt = 0
		s.setVoiceCue(
			"所有玩家已确认身份，游戏开始！请自由交流，杀手请暗中寻找老板并完成刺杀任务。",
			[]string{
				"所有玩家已确认身份，游戏开始！",
				"请自由交流，杀手请暗中寻找老板并完成刺杀任务。",
			},
		)
		s.appendLog("全员已确认身份，任务正式开始！")
	}
}

func (s *Session) handleMissionShootLocked(playerID string, data json.RawMessage) error {
	if s.phase != PhaseMission {
		return fmt.Errorf("当前不在任务阶段，无法开枪")
	}
	if s.wakeUpAt > 0 && s.nowMs() < s.wakeUpAt {
		return fmt.Errorf("天亮准备睁眼中，请稍候再开枪")
	}
	if playerID != s.killerID {
		return fmt.Errorf("只有杀手可以执行暗杀")
	}
	if s.bulletsLeft <= 0 {
		return fmt.Errorf("子弹已耗尽")
	}

	var payload struct {
		TargetID string `json:"targetId"`
	}
	if err := json.Unmarshal(data, &payload); err != nil || payload.TargetID == "" {
		return fmt.Errorf("请选择要击杀的目标玩家")
	}
	if payload.TargetID == playerID {
		return fmt.Errorf("不能对自己开枪")
	}
	if _, ok := s.playerMap[payload.TargetID]; !ok {
		return fmt.Errorf("目标玩家不存在")
	}
	if !s.alive[payload.TargetID] {
		return fmt.Errorf("该玩家已经出局")
	}

	s.bulletsLeft--
	targetLabel := s.playerLabel(payload.TargetID)
	shotLeadCue := fmt.Sprintf("%s，走你！", targetLabel)

	// Case A: Killer shot the Boss -> Friendly fire -> immediate Good win!
	if payload.TargetID == s.bossID {
		s.alive[s.bossID] = false
		s.elimReason[s.bossID] = ElimFriendlyFire
		summary := fmt.Sprintf("惊天乌龙！杀手 %s 竟然误杀了老板 %s！", s.playerLabel(s.killerID), targetLabel)
		outcome := ShotOutcome{
			Round:        s.currentRound,
			Hit:          false,
			FriendlyFire: true,
			EliminatedID: s.bossID,
			BulletsLeft:  s.bulletsLeft,
			TotalKills:   s.successfulKills,
			Summary:      summary,
		}
		s.lastShotOutcome = &outcome
		s.shotHistory = append(s.shotHistory, outcome)
		s.appendLog(fmt.Sprintf("第 %d 枪：%s", s.currentRound, summary))
		s.finishGameWithLeadCueLocked(
			FactionGood,
			fmt.Sprintf("惊天乌龙！杀手误杀了老板 %s，好人阵营直接获胜！", targetLabel),
			true,
			shotLeadCue,
		)
		return nil
	}

	// Case B: Killer hit the Boss's designated target!
	if payload.TargetID == s.currentTargetID {
		s.alive[payload.TargetID] = false
		s.elimReason[payload.TargetID] = ElimAssassinated
		s.successfulKills++

		summary := fmt.Sprintf("%s 被暗杀出局！本局禁止发言，且无法参与最终投票。", targetLabel)
		outcome := ShotOutcome{
			Round:        s.currentRound,
			Hit:          true,
			FriendlyFire: false,
			EliminatedID: payload.TargetID,
			BulletsLeft:  s.bulletsLeft,
			TotalKills:   s.successfulKills,
			Summary:      summary,
		}
		s.lastShotOutcome = &outcome
		s.shotHistory = append(s.shotHistory, outcome)
		s.appendLog(fmt.Sprintf("第 %d 枪命中：%s（击杀 %d/%d，剩余子弹 %d）", s.currentRound, targetLabel, s.successfulKills, s.config.TargetKills, s.bulletsLeft))

		// Reached target kills -> Enter final voting!
		if s.successfulKills >= s.config.TargetKills {
			s.enterVotingLocked(targetLabel)
			return nil
		}

		// Remaining bullets can no longer reach target kills -> Good wins immediately!
		if s.successfulKills+s.bulletsLeft < s.config.TargetKills {
			var reason string
			if s.bulletsLeft <= 0 {
				reason = fmt.Sprintf("%s 出局禁言，但杀手 %d 发子弹已全部耗尽（仅命中 %d/%d 次），好人阵营获胜！", targetLabel, s.config.TotalBullets, s.successfulKills, s.config.TargetKills)
			} else {
				reason = fmt.Sprintf("%s 出局禁言，但杀手剩余 %d 发子弹已无法完成 %d 次击杀（当前命中 %d 次），好人阵营获胜！", targetLabel, s.bulletsLeft, s.config.TargetKills, s.successfulKills)
			}
			s.finishGameWithLeadCueLocked(FactionGood, reason, false, shotLeadCue)
			return nil
		}

		// Continue to Boss Pick phase
		s.enterBossPickLocked(true, targetLabel)
		return nil
	}

	// Case C: Killer missed (shot a wrong civilian) -> Waste 1 bullet, civilian stays alive!
	summary := fmt.Sprintf("暗杀落空，无人出局！杀手浪费了一发子弹（剩余 %d 发）。", s.bulletsLeft)
	outcome := ShotOutcome{
		Round:        s.currentRound,
		Hit:          false,
		FriendlyFire: false,
		BulletsLeft:  s.bulletsLeft,
		TotalKills:   s.successfulKills,
		Summary:      summary,
	}
	s.lastShotOutcome = &outcome
	s.shotHistory = append(s.shotHistory, outcome)
	s.appendLog(fmt.Sprintf("第 %d 枪落空（瞄准 %s）：无人出局（击杀 %d/%d，剩余子弹 %d）", s.currentRound, targetLabel, s.successfulKills, s.config.TargetKills, s.bulletsLeft))

	if s.successfulKills+s.bulletsLeft < s.config.TargetKills {
		var reason string
		if s.bulletsLeft <= 0 {
			reason = fmt.Sprintf("暗杀落空！杀手 %d 发子弹已全部打完，未能完成 %d 次击杀，好人阵营获胜！", s.config.TotalBullets, s.config.TargetKills)
		} else {
			reason = fmt.Sprintf("暗杀落空！杀手剩余 %d 发子弹已无法完成 %d 次击杀（当前命中 %d 次），好人阵营获胜！", s.bulletsLeft, s.config.TargetKills, s.successfulKills)
		}
		s.finishGameWithLeadCueLocked(FactionGood, reason, false, shotLeadCue)
		return nil
	}

	s.enterBossPickLocked(false, targetLabel)
	return nil
}

func (s *Session) enterBossPickLocked(hit bool, shotTargetLabel string) {
	s.phase = PhaseBossPick
	s.phaseStartedAt = s.nowMs()
	s.wakeUpAt = 0

	lead := fmt.Sprintf("%s，走你！", shotTargetLabel)
	if hit {
		s.setVoiceCue(
			fmt.Sprintf("%s%s 被暗杀出局，请闭嘴，本局不能再发言。天黑请闭眼，请老板睁眼在手机上指定下一个目标。", lead, shotTargetLabel),
			[]string{
				lead,
				fmt.Sprintf("%s 被暗杀出局，请闭嘴，本局不能再发言。", shotTargetLabel),
				"天黑请闭眼，请老板睁眼在手机上指定下一个目标。",
			},
		)
	} else {
		s.setVoiceCue(
			fmt.Sprintf("%s暗杀落空，无人出局。天黑请闭眼，请老板睁眼在手机上指定下一个目标。", lead),
			[]string{
				lead,
				"暗杀落空，无人出局。",
				"天黑请闭眼，请老板睁眼在手机上指定下一个目标。",
			},
		)
	}
}

func (s *Session) handleBossSelectTargetLocked(playerID string, data json.RawMessage) error {
	if s.phase != PhaseBossPick {
		return fmt.Errorf("当前不在老板指定目标阶段")
	}
	if playerID != s.bossID {
		return fmt.Errorf("只有老板可以指定下一个击杀目标")
	}

	var payload struct {
		TargetID string `json:"targetId"`
	}
	if err := json.Unmarshal(data, &payload); err != nil || payload.TargetID == "" {
		return fmt.Errorf("请选择下一个击杀目标")
	}
	if payload.TargetID == s.bossID {
		return fmt.Errorf("不能指定自己为击杀目标")
	}
	if payload.TargetID == s.killerID {
		return fmt.Errorf("不能指定杀手为击杀目标")
	}
	if _, ok := s.playerMap[payload.TargetID]; !ok {
		return fmt.Errorf("目标玩家不存在")
	}
	if !s.alive[payload.TargetID] {
		return fmt.Errorf("该玩家已经出局，请选择存活好人")
	}

	s.currentTargetID = payload.TargetID
	s.enterMissionLocked(true)
	return nil
}

func (s *Session) enterVotingLocked(lastElimLabel string) {
	s.phase = PhaseVoting
	s.phaseStartedAt = s.nowMs()
	s.wakeUpAt = 0
	s.votes = make(map[string]string)

	lead := fmt.Sprintf("%s，走你！", lastElimLabel)
	s.setVoiceCue(
		fmt.Sprintf("%s%s 被暗杀出局，请闭嘴禁言。杀手已完成 %d 次击杀，进入最终投票环节！请所有存活玩家找出并投出老板，已出局玩家不可发言也不可投票。", lead, lastElimLabel, s.config.TargetKills),
		[]string{
			lead,
			fmt.Sprintf("%s 被暗杀出局，请闭嘴，本局不能再发言。", lastElimLabel),
			fmt.Sprintf("杀手已完成 %d 次击杀，现在进入最终投票环节！", s.config.TargetKills),
			"请所有存活玩家讨论并投票找出老板，已出局玩家不能发言也不能投票。",
		},
	)
	s.appendLog(fmt.Sprintf("杀手完成 %d 次击杀，进入最终投票环节（仅存活玩家可投票）。", s.config.TargetKills))
}

func (s *Session) handleVoteSubmitLocked(playerID string, data json.RawMessage) error {
	if s.phase != PhaseVoting {
		return fmt.Errorf("当前不在最终投票阶段")
	}
	if !s.alive[playerID] {
		return fmt.Errorf("你已出局禁言，无法参与最终投票")
	}
	if _, exists := s.votes[playerID]; exists {
		return fmt.Errorf("你已经完成投票，无法更改")
	}

	var payload struct {
		TargetID string `json:"targetId"` // "" means abstain
	}
	if err := json.Unmarshal(data, &payload); err != nil {
		return fmt.Errorf("投票数据无效")
	}
	if payload.TargetID != "" {
		if payload.TargetID == playerID {
			return fmt.Errorf("不能投票给自己")
		}
		if _, ok := s.playerMap[payload.TargetID]; !ok {
			return fmt.Errorf("投票目标不存在")
		}
		if !s.alive[payload.TargetID] {
			return fmt.Errorf("不能投票给已出局的玩家")
		}
	}

	s.votes[playerID] = payload.TargetID
	if len(s.votes) >= len(s.alivePlayerIDs()) {
		s.resolveVoteLocked()
	}
	return nil
}

func (s *Session) handleVoteForceFinishLocked(playerID string) error {
	if s.phase != PhaseVoting {
		return fmt.Errorf("当前不在最终投票阶段")
	}
	if !s.isHost(playerID) {
		return fmt.Errorf("仅房主可以强制结束投票")
	}
	abstained := 0
	for _, id := range s.alivePlayerIDs() {
		if _, exists := s.votes[id]; !exists {
			s.votes[id] = ""
			abstained++
		}
	}
	if abstained > 0 {
		s.appendLog(fmt.Sprintf("房主强制结束投票，%d 名未投票玩家自动计为弃票。", abstained))
	}
	s.resolveVoteLocked()
	return nil
}

func (s *Session) resolveVoteLocked() {
	tally := make(map[string]int)
	records := make([]VoteRecord, 0, len(s.votes))
	abstainCount := 0

	for _, p := range s.players {
		if !s.alive[p.ID] {
			continue
		}
		target, ok := s.votes[p.ID]
		if !ok {
			continue
		}
		records = append(records, VoteRecord{
			VoterID:  p.ID,
			TargetID: target,
		})
		if target == "" {
			abstainCount++
		} else {
			tally[target]++
		}
	}

	maxVotes := 0
	topCandidates := make([]string, 0)
	for tid, cnt := range tally {
		if cnt > maxVotes {
			maxVotes = cnt
			topCandidates = []string{tid}
		} else if cnt == maxVotes {
			topCandidates = append(topCandidates, tid)
		}
	}

	isTie := maxVotes == 0 || len(topCandidates) > 1
	eliminatedID := ""
	bossCaught := false
	var summary string

	if isTie {
		if maxVotes == 0 {
			summary = "全员弃票，未能投出老板！坏人阵营获胜！"
		} else {
			summary = fmt.Sprintf("最高票（%d 票）出现平票，未能投出老板！坏人阵营获胜！", maxVotes)
		}
	} else {
		eliminatedID = topCandidates[0]
		s.alive[eliminatedID] = false
		s.elimReason[eliminatedID] = ElimVotedOut
		if eliminatedID == s.bossID {
			bossCaught = true
			summary = fmt.Sprintf("%s 以 %d 票被投出，TA 正是幕后老板！好人阵营获胜！", s.playerLabel(eliminatedID), maxVotes)
		} else {
			summary = fmt.Sprintf("%s 以 %d 票被投出，但 TA 并非老板（真老板为 %s）！坏人阵营获胜！", s.playerLabel(eliminatedID), maxVotes, s.playerLabel(s.bossID))
		}
	}

	s.voteOutcome = &VoteOutcome{
		Records:      records,
		Tally:        tally,
		AbstainCount: abstainCount,
		IsTie:        isTie,
		EliminatedID: eliminatedID,
		BossCaught:   bossCaught,
		Summary:      summary,
	}
	s.appendLog("最终投票：" + summary)

	if bossCaught {
		s.finishGameLocked(FactionGood, summary, false)
	} else {
		s.finishGameLocked(FactionEvil, summary, false)
	}
}

func (s *Session) finishGameLocked(winner Faction, reason string, friendlyFire bool) {
	s.finishGameWithLeadCueLocked(winner, reason, friendlyFire, "")
}

func (s *Session) finishGameWithLeadCueLocked(winner Faction, reason string, friendlyFire bool, leadCue string) {
	s.phase = PhaseGameOver
	s.phaseStartedAt = s.nowMs()
	s.wakeUpAt = 0
	s.winner = winner
	s.winReason = reason
	s.friendlyFireEnd = friendlyFire

	var text string
	var seq []string
	if winner == FactionGood {
		text = "游戏结束！好人阵营获胜！" + reason
		seq = []string{
			"游戏结束，好人阵营获胜！",
			reason,
			fmt.Sprintf("本局老板是 %s，杀手是 %s。", s.playerLabel(s.bossID), s.playerLabel(s.killerID)),
		}
	} else {
		text = "游戏结束！坏人阵营获胜！" + reason
		seq = []string{
			"游戏结束，老板与杀手获胜！",
			reason,
			fmt.Sprintf("本局老板是 %s，杀手是 %s。", s.playerLabel(s.bossID), s.playerLabel(s.killerID)),
		}
	}
	if leadCue != "" {
		text = leadCue + text
		seq = append([]string{leadCue}, seq...)
	}
	s.setVoiceCue(text, seq)
	s.appendLog("终局：" + reason)
}

// StepBots drives AI bot players for testing / solo fill-in.
func (s *Session) StepBots() bool {
	s.mu.Lock()
	defer s.mu.Unlock()

	changed := false

	switch s.phase {
	case PhaseBriefing:
		// Bots automatically mark ready; actual transition still waits for humans & 5s lock.
		for _, p := range s.players {
			if p.IsBot && !s.briefingReady[p.ID] {
				s.briefingReady[p.ID] = true
				changed = true
			}
		}
		if len(s.briefingReady) >= len(s.players) && s.nowMs() >= s.briefingUnlockAt {
			s.enterMissionLocked(false)
			changed = true
		}

	case PhaseMission:
		// Respect wake-up delay and give humans time to hear voice prompts before bot shoots.
		now := s.nowMs()
		if (s.wakeUpAt > 0 && now < s.wakeUpAt) || now < s.phaseStartedAt+2500 {
			return false
		}
		// If the killer is a bot, pick a random alive non-self target to shoot.
		if killer, ok := s.playerMap[s.killerID]; ok && killer.IsBot && s.bulletsLeft > 0 {
			candidates := make([]string, 0)
			for _, p := range s.players {
				if p.ID != s.killerID && s.alive[p.ID] {
					candidates = append(candidates, p.ID)
				}
			}
			if len(candidates) > 0 {
				target := candidates[s.rng.Intn(len(candidates))]
				raw, _ := json.Marshal(map[string]string{"targetId": target})
				if err := s.handleMissionShootLocked(s.killerID, raw); err == nil {
					changed = true
				}
			}
		}

	case PhaseBossPick:
		// Give humans time to hear the night prompt before bot boss picks.
		if s.nowMs() < s.phaseStartedAt+2500 {
			return false
		}
		// If the boss is a bot, pick a random alive civilian (never boss or killer).
		if boss, ok := s.playerMap[s.bossID]; ok && boss.IsBot {
			candidates := make([]string, 0)
			for _, p := range s.players {
				if p.ID != s.bossID && p.ID != s.killerID && s.alive[p.ID] {
					candidates = append(candidates, p.ID)
				}
			}
			if len(candidates) > 0 {
				target := candidates[s.rng.Intn(len(candidates))]
				raw, _ := json.Marshal(map[string]string{"targetId": target})
				if err := s.handleBossSelectTargetLocked(s.bossID, raw); err == nil {
					changed = true
				}
			}
		}

	case PhaseVoting:
		for _, p := range s.players {
			if !p.IsBot || !s.alive[p.ID] {
				continue
			}
			if _, voted := s.votes[p.ID]; voted {
				continue
			}
			candidates := make([]string, 0)
			for _, other := range s.players {
				if other.ID != p.ID && s.alive[other.ID] {
					if p.ID == s.bossID && other.ID == s.bossID {
						continue
					}
					candidates = append(candidates, other.ID)
				}
			}
			target := ""
			if len(candidates) > 0 {
				target = candidates[s.rng.Intn(len(candidates))]
			}
			raw, _ := json.Marshal(map[string]string{"targetId": target})
			if err := s.handleVoteSubmitLocked(p.ID, raw); err == nil {
				changed = true
			}
			if s.phase != PhaseVoting {
				break
			}
		}
	}

	return changed
}

func (s *Session) StateForPlayer(playerID string) (json.RawMessage, error) {
	s.mu.Lock()
	defer s.mu.Unlock()

	playersView := make([]PlayerStatus, 0, len(s.players))
	aliveCount := 0
	for _, p := range s.players {
		isAlive := s.alive[p.ID]
		if isAlive {
			aliveCount++
		}
		playersView = append(playersView, PlayerStatus{
			ID:         p.ID,
			Nickname:   p.Nickname,
			AvatarID:   p.AvatarID,
			Seat:       p.Seat,
			IsHost:     p.IsHost,
			IsBot:      p.IsBot,
			Alive:      isAlive,
			ElimReason: s.elimReason[p.ID],
		})
	}

	briefingReadyIDs := make([]string, 0, len(s.briefingReady))
	for id := range s.briefingReady {
		briefingReadyIDs = append(briefingReadyIDs, id)
	}
	sort.Strings(briefingReadyIDs)

	votedIDs := make([]string, 0, len(s.votes))
	for id := range s.votes {
		votedIDs = append(votedIDs, id)
	}
	sort.Strings(votedIDs)

	myRoleID := s.roles[playerID]
	priv := PrivateInfo{
		Role:    GetRoleInfo(myRoleID),
		CanVote: s.phase == PhaseVoting && s.alive[playerID],
	}
	if target, ok := s.votes[playerID]; ok {
		priv.HasVoted = true
		priv.MyVoteTarget = target
	}
	if myRoleID == RoleBoss || myRoleID == RoleKiller {
		sig := s.signal
		priv.SecretSignal = &sig
	}
	if myRoleID == RoleBoss {
		priv.CurrentTargetID = s.currentTargetID
		selectable := make([]string, 0, len(s.players))
		for _, p := range s.players {
			if p.ID != s.bossID && p.ID != s.killerID && s.alive[p.ID] {
				selectable = append(selectable, p.ID)
			}
		}
		priv.SelectableTargetIDs = selectable
	}

	var revealedRoles []RevealedRole
	var revealedSignal *SecretSignal
	if s.phase == PhaseGameOver {
		sig := s.signal
		revealedSignal = &sig
		revealedRoles = make([]RevealedRole, 0, len(s.players))
		for _, p := range s.players {
			revealedRoles = append(revealedRoles, RevealedRole{
				PlayerID: p.ID,
				Role:     GetRoleInfo(s.roles[p.ID]),
			})
		}
	}

	shotHistory := s.shotHistory
	if shotHistory == nil {
		shotHistory = make([]ShotOutcome, 0)
	}
	historyLog := s.historyLog
	if historyLog == nil {
		historyLog = make([]string, 0)
	}

	view := PlayerScopedState{
		GameID:           GameID,
		RoomCode:         s.roomCode,
		Phase:            s.phase,
		CurrentRound:     s.currentRound,
		ServerNow:        s.nowMs(),
		PhaseStartedAt:   s.phaseStartedAt,
		BriefingUnlockAt: s.briefingUnlockAt,
		WakeUpAt:         s.wakeUpAt,
		Config:           s.config,
		Players:          playersView,
		AliveCount:       aliveCount,
		BulletsLeft:      s.bulletsLeft,
		TotalBullets:     s.config.TotalBullets,
		SuccessfulKills:  s.successfulKills,
		TargetKills:      s.config.TargetKills,
		MyPrivate:        priv,
		BriefingReadyIDs: briefingReadyIDs,
		VotedPlayerIDs:   votedIDs,
		LastShotOutcome:  s.lastShotOutcome,
		ShotHistory:      shotHistory,
		VoteOutcome:      s.voteOutcome,
		Winner:           s.winner,
		WinReason:        s.winReason,
		FriendlyFireEnd:  s.friendlyFireEnd,
		RevealedSignal:   revealedSignal,
		RevealedRoles:    revealedRoles,
		VoiceCue:         s.voiceCue,
		HistoryLog:       historyLog,
	}
	return json.Marshal(view)
}
