package foolkiller

import (
	"encoding/json"
	"fmt"
	"math/rand"
	"sort"
	"strings"
	"sync"
	"time"

	"velvetpass/server/internal/engine"
	"velvetpass/server/internal/protocol"
)

const GameID = "fool_killer"

// Phases of the Fool Killer state machine.
const (
	PhaseBriefing      = "briefing"
	PhaseMingle        = "mingle"
	PhaseAssassination = "assassination"
	PhaseNightResult   = "night_result"
	PhaseDiscussion    = "discussion"
	PhaseVoting        = "voting"
	PhaseVoteResult    = "vote_result"
	PhaseGameOver      = "game_over"
)

// Actions accepted from clients.
const (
	ActionBriefingConfirm     = "briefing.confirm"
	ActionBriefingFinish      = "briefing.finish"
	ActionMingleLink          = "mingle.link"
	ActionMingleMarkTarget    = "mingle.mark_target"
	ActionMingleFinish        = "mingle.finish"
	ActionAssassinationAct    = "assassination.act"
	ActionAssassinationCover  = "assassination.cover"
	ActionAssassinationForce  = "assassination.force_resolve"
	ActionNightResultContinue = "result.continue"
	ActionDiscussionStartVote = "discussion.start_vote"
	ActionVoteSubmit          = "vote.submit"
	ActionVoteContinue        = "vote.continue"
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
		Tagline:        "双盲接头 · 暗号暗杀 · 4–10 人爆笑聚会推理",
		MinPlayers:     4,
		MaxPlayers:     10,
		RecommendedMin: 5,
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
		if err := json.Unmarshal(rawConfig, &parsed); err == nil {
			cfg = parsed
		}
	}
	norm, err := NormalizeAndValidateConfig(len(players), cfg)
	if err != nil {
		return nil, err
	}

	rng := rand.New(rand.NewSource(time.Now().UnixNano()))
	deck, err := BuildRoleDeck(len(players), norm, rng)
	if err != nil {
		return nil, err
	}

	copied := make([]protocol.PlayerInfo, len(players))
	copy(copied, players)
	sort.Slice(copied, func(i, j int) bool { return copied[i].Seat < copied[j].Seat })

	roles := make(map[string]RoleID, len(copied))
	playerMap := make(map[string]protocol.PlayerInfo, len(copied))
	alive := make(map[string]bool, len(copied))
	bossID := ""
	killerIDs := make([]string, 0, norm.KillerCount)

	for i, p := range copied {
		roles[p.ID] = deck[i]
		playerMap[p.ID] = p
		alive[p.ID] = true
		if deck[i] == RoleBoss {
			bossID = p.ID
		} else if deck[i] == RoleKiller {
			killerIDs = append(killerIDs, p.ID)
		}
	}

	signal := PickRandomSignal(rng)

	s := &Session{
		roomCode:        roomCode,
		config:          norm,
		players:         copied,
		playerMap:       playerMap,
		roles:           roles,
		bossID:          bossID,
		killerIDs:       killerIDs,
		alive:           alive,
		elimReason:      make(map[string]string),
		signal:          signal,
		phase:           PhaseBriefing,
		currentRound:    1,
		phaseStartedAt:  time.Now().UnixMilli(),
		briefingReady:   make(map[string]bool),
		linkGuesses:     make(map[string]string),
		linkedKillers:   make(map[string]bool),
		nightSubmitted:  make(map[string]bool),
		killerTargets:   make(map[string]string),
		votes:           make(map[string]string),
		roundHistory:    make([]RoundSummary, 0),
		historyLog:      make([]string, 0),
		rng:             rng,
		startedAt:       time.Now().UnixMilli(),
	}

	for _, p := range copied {
		if p.IsBot {
			s.briefingReady[p.ID] = true
		}
	}

	s.setVoiceCue("欢迎来到笨蛋杀手。请各位玩家暗中查看手机上的身份卡片，老板与杀手请牢记本局秘密暗号，切勿让身旁玩家看到。", []string{
		"欢迎来到笨蛋杀手。",
		"请各位玩家暗中查看自己的身份卡片。",
		"老板与杀手请牢记本局接头暗号，准备就绪后点击确认。",
	})
	s.appendLog("游戏开始！各位玩家正在秘密查看身份与接头暗号。")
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

type NightOutcome struct {
	Round          int      `json:"round"`
	EliminatedIDs  []string `json:"eliminatedIds"`
	FriendlyFire   bool     `json:"friendlyFire"`
	FriendlyKiller string   `json:"friendlyKiller,omitempty"`
	Summary        string   `json:"summary"`
}

type VoteRecord struct {
	VoterID  string `json:"voterId"`
	TargetID string `json:"targetId"` // "" means abstain
}

type VoteOutcome struct {
	Round        int            `json:"round"`
	Records      []VoteRecord   `json:"records"`
	Tally        map[string]int `json:"tally"`
	AbstainCount int            `json:"abstainCount"`
	IsTie        bool           `json:"isTie"`
	EliminatedID string         `json:"eliminatedId,omitempty"`
	Summary      string         `json:"summary"`
}

type RoundSummary struct {
	Round        int           `json:"round"`
	NightOutcome *NightOutcome `json:"nightOutcome,omitempty"`
	VoteOutcome  *VoteOutcome  `json:"voteOutcome,omitempty"`
}

type RevealedRole struct {
	PlayerID string   `json:"playerId"`
	Role     RoleInfo `json:"role"`
	Linked   bool     `json:"linked,omitempty"`
}

// PrivateInfo holds strictly player-scoped secret info.
type PrivateInfo struct {
	Role           RoleInfo      `json:"role"`
	SecretSignal   *SecretSignal `json:"secretSignal,omitempty"`
	Linked         bool          `json:"linked"`
	LinkedPartner  []string      `json:"linkedPartnerIds,omitempty"`
	MyLinkGuess    string        `json:"myLinkGuess,omitempty"`
	BossMarkedID   string        `json:"bossMarkedTargetId,omitempty"`
	HasSubmitted   bool          `json:"hasSubmitted"`
	MyNightTarget  string        `json:"myNightTarget,omitempty"`
	MyVoteTarget   string        `json:"myVoteTarget,omitempty"`
	HasVoted       bool          `json:"hasVoted"`
}

type PlayerScopedState struct {
	GameID            string         `json:"gameId"`
	RoomCode          string         `json:"roomCode"`
	Phase             string         `json:"phase"`
	CurrentRound      int            `json:"currentRound"`
	PhaseStartedAt    int64          `json:"phaseStartedAt"`
	Config            GameConfig     `json:"config"`
	Players           []PlayerStatus `json:"players"`
	AliveCount        int            `json:"aliveCount"`
	MyPrivate         PrivateInfo    `json:"myPrivate"`
	BriefingReadyIDs  []string       `json:"briefingReadyIds"`
	NightSubmittedIDs []string       `json:"nightSubmittedIds"`
	VotedPlayerIDs    []string       `json:"votedPlayerIds"`
	LastNightOutcome  *NightOutcome  `json:"lastNightOutcome,omitempty"`
	LastVoteOutcome   *VoteOutcome   `json:"lastVoteOutcome,omitempty"`
	RoundHistory      []RoundSummary `json:"roundHistory"`
	Winner            Faction        `json:"winner,omitempty"`
	WinReason         string         `json:"winReason,omitempty"`
	FriendlyFireEnd   bool           `json:"friendlyFireEnd,omitempty"`
	RevealedSignal    *SecretSignal  `json:"revealedSignal,omitempty"`
	RevealedRoles     []RevealedRole `json:"revealedRoles,omitempty"`
	VoiceCue          VoiceCue       `json:"voiceCue"`
	HistoryLog        []string       `json:"historyLog"`
}

type Session struct {
	mu             sync.Mutex
	roomCode       string
	config         GameConfig
	players        []protocol.PlayerInfo
	playerMap      map[string]protocol.PlayerInfo
	roles          map[string]RoleID
	bossID         string
	killerIDs      []string
	alive          map[string]bool
	elimReason     map[string]string
	signal         SecretSignal
	phase          string
	currentRound   int
	phaseStartedAt int64

	briefingReady map[string]bool

	// Double-blind link state:
	// linkGuesses[playerID] = guessed partner playerID
	// linkedKillers[killerID] = true once Boss and that Killer mutually selected each other
	linkGuesses      map[string]string
	linkedKillers    map[string]bool
	bossMarkedTarget string

	// Night assassination state:
	nightSubmitted map[string]bool
	killerTargets  map[string]string // killerID -> targetID ("" means skip/empty kill)

	// Voting state:
	votes map[string]string // voterID -> targetID ("" means abstain)

	lastNightOutcome *NightOutcome
	lastVoteOutcome  *VoteOutcome
	roundHistory     []RoundSummary

	winner          Faction
	winReason       string
	friendlyFireEnd bool

	voiceCue   VoiceCue
	historyLog []string
	rng        *rand.Rand
	startedAt  int64
}

func (s *Session) GameID() string { return GameID }

func (s *Session) setVoiceCue(text string, sequence []string) {
	s.voiceCue = VoiceCue{
		ID:       s.voiceCue.ID + 1,
		Text:     text,
		Sequence: sequence,
	}
}

func (s *Session) appendLog(entry string) {
	s.historyLog = append(s.historyLog, entry)
	if len(s.historyLog) > 60 {
		s.historyLog = s.historyLog[len(s.historyLog)-60:]
	}
}

func (s *Session) playerLabel(id string) string {
	if p, ok := s.playerMap[id]; ok {
		return fmt.Sprintf("%d号 %s", p.Seat, p.Nickname)
	}
	return id
}

func (s *Session) alivePlayerIDs() []string {
	ids := make([]string, 0, len(s.players))
	for _, p := range s.players {
		if s.alive[p.ID] {
			ids = append(ids, p.ID)
		}
	}
	return ids
}

func (s *Session) countAliveByFaction() (good int, evil int) {
	for _, p := range s.players {
		if !s.alive[p.ID] {
			continue
		}
		if s.roles[p.ID] == RoleCivilian {
			good++
		} else {
			evil++
		}
	}
	return good, evil
}

func (s *Session) hasEvilParityWin(goodAlive, evilAlive int) bool {
	if evilAlive <= 0 {
		return false
	}
	if len(s.players) == 4 {
		// 4-player game starts 2v2: evil wins once outnumbering good (2v1) or reaching 1v1.
		return evilAlive > goodAlive || (goodAlive <= 1 && evilAlive >= goodAlive)
	}
	return evilAlive >= goodAlive
}

func (s *Session) isHost(playerID string) bool {
	p, ok := s.playerMap[playerID]
	return ok && p.IsHost
}

func (s *Session) HandleAction(playerID string, action string, data json.RawMessage) error {
	s.mu.Lock()
	defer s.mu.Unlock()

	if _, ok := s.playerMap[playerID]; !ok {
		return fmt.Errorf("玩家不在本局游戏中")
	}

	switch action {
	case ActionBriefingConfirm:
		return s.handleBriefingConfirm(playerID)
	case ActionBriefingFinish:
		return s.handleBriefingFinish(playerID)
	case ActionMingleLink:
		return s.handleMingleLink(playerID, data)
	case ActionMingleMarkTarget:
		return s.handleMingleMarkTarget(playerID, data)
	case ActionMingleFinish:
		return s.handleMingleFinish(playerID)
	case ActionAssassinationAct:
		return s.handleAssassinationAct(playerID, data)
	case ActionAssassinationCover:
		return s.handleAssassinationCover(playerID)
	case ActionAssassinationForce:
		return s.handleAssassinationForce(playerID)
	case ActionNightResultContinue:
		return s.handleNightResultContinue(playerID)
	case ActionDiscussionStartVote:
		return s.handleDiscussionStartVote(playerID)
	case ActionVoteSubmit:
		return s.handleVoteSubmit(playerID, data)
	case ActionVoteContinue:
		return s.handleVoteContinue(playerID)
	default:
		return fmt.Errorf("未知操作: %s", action)
	}
}

func (s *Session) handleBriefingConfirm(playerID string) error {
	if s.phase != PhaseBriefing {
		return fmt.Errorf("当前不在看牌阶段")
	}
	s.briefingReady[playerID] = true
	if len(s.briefingReady) >= len(s.players) {
		s.enterMingleLocked()
	}
	return nil
}

func (s *Session) handleBriefingFinish(playerID string) error {
	if s.phase != PhaseBriefing {
		return fmt.Errorf("当前不在看牌阶段")
	}
	if !s.isHost(playerID) {
		return fmt.Errorf("仅房主可以提前开始第一轮")
	}
	s.enterMingleLocked()
	return nil
}

func (s *Session) enterMingleLocked() {
	s.phase = PhaseMingle
	s.phaseStartedAt = time.Now().UnixMilli()
	s.nightSubmitted = make(map[string]bool)
	s.killerTargets = make(map[string]string)
	s.votes = make(map[string]string)
	// Clear marked target if previously marked player is no longer alive.
	if s.bossMarkedTarget != "" && !s.alive[s.bossMarkedTarget] {
		s.bossMarkedTarget = ""
	}
	s.setVoiceCue(
		fmt.Sprintf("第 %d 轮自由互动开始！大家可以聊天观察彼此，老板与杀手请暗中对暗号接头。", s.currentRound),
		[]string{
			fmt.Sprintf("第 %d 轮自由互动开始。", s.currentRound),
			"大家可以自由聊天或走动，老板与杀手请趁机通过暗号接头。",
		},
	)
	s.appendLog(fmt.Sprintf("第 %d 轮：进入自由互动与暗号接头阶段。", s.currentRound))
}

func (s *Session) handleMingleLink(playerID string, data json.RawMessage) error {
	if s.phase != PhaseMingle {
		return fmt.Errorf("仅在自由互动阶段可以尝试接头认亲")
	}
	if !s.alive[playerID] {
		return fmt.Errorf("出局玩家无法操作")
	}
	role := s.roles[playerID]
	if role != RoleBoss && role != RoleKiller {
		return fmt.Errorf("只有老板与杀手可以进行接头认亲")
	}

	var payload struct {
		TargetID string `json:"targetId"`
	}
	if err := json.Unmarshal(data, &payload); err != nil {
		return fmt.Errorf("参数无效")
	}
	if payload.TargetID == "" || payload.TargetID == playerID || !s.alive[payload.TargetID] {
		return fmt.Errorf("请选择一名其他存活玩家作为接头对象")
	}

	s.linkGuesses[playerID] = payload.TargetID

	// Check mutual match between Boss and Killer(s).
	if role == RoleBoss {
		if s.roles[payload.TargetID] == RoleKiller && s.linkGuesses[payload.TargetID] == playerID {
			s.linkedKillers[payload.TargetID] = true
		}
	} else if role == RoleKiller {
		if payload.TargetID == s.bossID && s.linkGuesses[s.bossID] == playerID {
			s.linkedKillers[playerID] = true
		}
	}
	return nil
}

func (s *Session) handleMingleMarkTarget(playerID string, data json.RawMessage) error {
	if s.phase != PhaseMingle {
		return fmt.Errorf("仅在自由互动阶段可以标记悬赏目标")
	}
	if !s.alive[playerID] || s.roles[playerID] != RoleBoss {
		return fmt.Errorf("只有存活的老板可以标记悬赏目标")
	}

	var payload struct {
		TargetID string `json:"targetId"`
	}
	if err := json.Unmarshal(data, &payload); err != nil {
		return fmt.Errorf("参数无效")
	}
	if payload.TargetID == "" {
		s.bossMarkedTarget = ""
		return nil
	}
	if payload.TargetID == playerID || !s.alive[payload.TargetID] {
		return fmt.Errorf("悬赏目标必须是其他存活玩家")
	}
	s.bossMarkedTarget = payload.TargetID
	return nil
}

func (s *Session) handleMingleFinish(playerID string) error {
	if s.phase != PhaseMingle {
		return fmt.Errorf("当前不在自由互动阶段")
	}
	if !s.isHost(playerID) {
		return fmt.Errorf("仅房主可以结束互动并进入暗杀阶段")
	}
	s.enterAssassinationLocked()
	return nil
}

func (s *Session) enterAssassinationLocked() {
	s.phase = PhaseAssassination
	s.phaseStartedAt = time.Now().UnixMilli()
	s.nightSubmitted = make(map[string]bool)
	s.killerTargets = make(map[string]string)

	s.setVoiceCue(
		"互动结束！请全体玩家低头看手机进入秘密暗杀阶段。所有存活玩家请完成屏幕操作以隐藏身份。",
		[]string{
			"自由互动结束，进入秘密暗杀阶段。",
			"请所有存活玩家低头操作手机：杀手选择暗杀目标，其他玩家请点击掩护确认。",
		},
	)
	s.appendLog(fmt.Sprintf("第 %d 轮：进入秘密暗杀阶段。", s.currentRound))
}

func (s *Session) handleAssassinationAct(playerID string, data json.RawMessage) error {
	if s.phase != PhaseAssassination {
		return fmt.Errorf("当前不在秘密暗杀阶段")
	}
	if !s.alive[playerID] {
		return fmt.Errorf("出局玩家无法操作")
	}
	if s.roles[playerID] != RoleKiller {
		return fmt.Errorf("只有杀手可以执行暗杀")
	}
	if s.nightSubmitted[playerID] {
		return fmt.Errorf("你本轮已完成暗杀操作")
	}

	var payload struct {
		TargetID string `json:"targetId"` // "" means skip / empty kill
	}
	if err := json.Unmarshal(data, &payload); err != nil {
		return fmt.Errorf("参数无效")
	}
	if payload.TargetID != "" {
		if payload.TargetID == playerID {
			return fmt.Errorf("不能暗杀自己")
		}
		if !s.alive[payload.TargetID] {
			return fmt.Errorf("目标玩家已出局或不存在")
		}
	}

	s.killerTargets[playerID] = payload.TargetID
	s.nightSubmitted[playerID] = true
	s.checkAssassinationCompleteLocked()
	return nil
}

func (s *Session) handleAssassinationCover(playerID string) error {
	if s.phase != PhaseAssassination {
		return fmt.Errorf("当前不在秘密暗杀阶段")
	}
	if !s.alive[playerID] {
		return fmt.Errorf("出局玩家无法操作")
	}
	if s.roles[playerID] == RoleKiller {
		return fmt.Errorf("杀手请执行暗杀或选择空刀")
	}
	s.nightSubmitted[playerID] = true
	s.checkAssassinationCompleteLocked()
	return nil
}

func (s *Session) handleAssassinationForce(playerID string) error {
	if s.phase != PhaseAssassination {
		return fmt.Errorf("当前不在秘密暗杀阶段")
	}
	if !s.isHost(playerID) {
		return fmt.Errorf("仅房主可以强制结算暗杀阶段")
	}
	s.resolveAssassinationLocked()
	return nil
}

func (s *Session) checkAssassinationCompleteLocked() {
	for _, p := range s.players {
		if s.alive[p.ID] && !s.nightSubmitted[p.ID] {
			return
		}
	}
	s.resolveAssassinationLocked()
}

func (s *Session) resolveAssassinationLocked() {
	// Check if any killer targeted the Boss (friendly fire -> immediate Good win!).
	friendlyKiller := ""
	eliminatedSet := make(map[string]bool)
	eliminated := make([]string, 0)

	for _, kid := range s.killerIDs {
		if !s.alive[kid] {
			continue
		}
		target := s.killerTargets[kid]
		if target == "" || !s.alive[target] {
			continue
		}
		if target == s.bossID {
			friendlyKiller = kid
		}
		if !eliminatedSet[target] {
			eliminatedSet[target] = true
			eliminated = append(eliminated, target)
		}
	}

	// Sort eliminated IDs by seat for deterministic presentation.
	sort.Slice(eliminated, func(i, j int) bool {
		return s.playerMap[eliminated[i]].Seat < s.playerMap[eliminated[j]].Seat
	})

	if friendlyKiller != "" {
		s.alive[s.bossID] = false
		s.elimReason[s.bossID] = ElimFriendlyFire
		outcome := &NightOutcome{
			Round:          s.currentRound,
			EliminatedIDs:  []string{s.bossID},
			FriendlyFire:   true,
			FriendlyKiller: friendlyKiller,
			Summary:        fmt.Sprintf("惊天乌龙！杀手 %s 竟然亲手刀掉了自己的老板 %s！", s.playerLabel(friendlyKiller), s.playerLabel(s.bossID)),
		}
		s.lastNightOutcome = outcome
		s.recordNightOutcomeLocked(outcome)
		s.finishGameLocked(
			FactionGood,
			fmt.Sprintf("惊天乌龙！杀手 %s 误杀了老板 %s，好人阵营直接获胜！", s.playerLabel(friendlyKiller), s.playerLabel(s.bossID)),
			true,
		)
		return
	}

	// Normal eliminations.
	for _, tid := range eliminated {
		s.alive[tid] = false
		s.elimReason[tid] = ElimAssassinated
	}

	var summary string
	if len(eliminated) == 0 {
		summary = "昨晚是个平安夜，杀手似乎迷路了，无人出局。"
	} else {
		names := make([]string, 0, len(eliminated))
		for _, tid := range eliminated {
			names = append(names, s.playerLabel(tid))
		}
		summary = fmt.Sprintf("暗杀发生！%s 惨遭淘汰出局。", strings.Join(names, "、"))
	}

	outcome := &NightOutcome{
		Round:         s.currentRound,
		EliminatedIDs: eliminated,
		FriendlyFire:  false,
		Summary:       summary,
	}
	s.lastNightOutcome = outcome
	s.recordNightOutcomeLocked(outcome)
	s.appendLog(fmt.Sprintf("第 %d 轮暗杀：%s", s.currentRound, summary))

	// Check victory condition: evil alive >= good alive -> Evil wins!
	goodAlive, evilAlive := s.countAliveByFaction()
	if s.hasEvilParityWin(goodAlive, evilAlive) {
		s.finishGameLocked(
			FactionEvil,
			fmt.Sprintf("杀手阵营存活人数（%d）已追平或反超好人（%d），杀手阵营获胜！", evilAlive, goodAlive),
			false,
		)
		return
	}

	s.phase = PhaseNightResult
	s.phaseStartedAt = time.Now().UnixMilli()
	s.setVoiceCue(summary, []string{"天亮了。", summary})
}

func (s *Session) recordNightOutcomeLocked(outcome *NightOutcome) {
	cp := *outcome
	for i := range s.roundHistory {
		if s.roundHistory[i].Round == outcome.Round {
			s.roundHistory[i].NightOutcome = &cp
			return
		}
	}
	s.roundHistory = append(s.roundHistory, RoundSummary{
		Round:        outcome.Round,
		NightOutcome: &cp,
	})
}

func (s *Session) recordVoteOutcomeLocked(outcome *VoteOutcome) {
	cp := *outcome
	for i := range s.roundHistory {
		if s.roundHistory[i].Round == outcome.Round {
			s.roundHistory[i].VoteOutcome = &cp
			return
		}
	}
	s.roundHistory = append(s.roundHistory, RoundSummary{
		Round:       outcome.Round,
		VoteOutcome: &cp,
	})
}

func (s *Session) handleNightResultContinue(playerID string) error {
	if s.phase != PhaseNightResult {
		return fmt.Errorf("当前不在案情公布阶段")
	}
	if !s.isHost(playerID) {
		return fmt.Errorf("仅房主可以推进到自由讨论阶段")
	}
	s.phase = PhaseDiscussion
	s.phaseStartedAt = time.Now().UnixMilli()
	s.setVoiceCue(
		fmt.Sprintf("第 %d 轮自由讨论开始，请大家复盘刚才的暗号与异常举动，找出隐藏的老板和杀手！", s.currentRound),
		[]string{
			fmt.Sprintf("第 %d 轮自由讨论开始。", s.currentRound),
			"请大家积极发言盘逻辑，找出隐藏的老板和杀手。",
		},
	)
	s.appendLog(fmt.Sprintf("第 %d 轮：进入自由讨论阶段。", s.currentRound))
	return nil
}

func (s *Session) handleDiscussionStartVote(playerID string) error {
	if s.phase != PhaseDiscussion {
		return fmt.Errorf("当前不在自由讨论阶段")
	}
	if !s.isHost(playerID) {
		return fmt.Errorf("仅房主可以发起放逐投票")
	}
	s.phase = PhaseVoting
	s.phaseStartedAt = time.Now().UnixMilli()
	s.votes = make(map[string]string)
	s.setVoiceCue(
		"讨论结束！请所有存活玩家在手机上秘密投票，放逐你认为最可疑的玩家。",
		[]string{
			"讨论结束，进入放逐投票阶段。",
			"请所有存活玩家在手机上秘密投票，也可以选择弃票。",
		},
	)
	s.appendLog(fmt.Sprintf("第 %d 轮：开启放逐投票。", s.currentRound))
	return nil
}

func (s *Session) handleVoteSubmit(playerID string, data json.RawMessage) error {
	if s.phase != PhaseVoting {
		return fmt.Errorf("当前不在放逐投票阶段")
	}
	if !s.alive[playerID] {
		return fmt.Errorf("出局玩家无法投票")
	}
	if _, already := s.votes[playerID]; already {
		return fmt.Errorf("你已完成本轮投票")
	}

	var payload struct {
		TargetID string `json:"targetId"` // "" means abstain
	}
	if err := json.Unmarshal(data, &payload); err != nil {
		return fmt.Errorf("投票参数无效")
	}
	if payload.TargetID != "" && !s.alive[payload.TargetID] {
		return fmt.Errorf("只能投票给存活的玩家")
	}

	s.votes[playerID] = payload.TargetID
	if len(s.votes) >= len(s.alivePlayerIDs()) {
		s.resolveVoteLocked()
	}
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
	var summary string
	if isTie {
		if maxVotes == 0 {
			summary = "全员弃票，本轮无人被放逐。"
		} else {
			summary = fmt.Sprintf("最高票（%d 票）出现平票，本轮无人被放逐，直接进入下一轮。", maxVotes)
		}
	} else {
		eliminatedID = topCandidates[0]
		s.alive[eliminatedID] = false
		s.elimReason[eliminatedID] = ElimVotedOut
		summary = fmt.Sprintf("%s 以 %d 票被放逐出局！", s.playerLabel(eliminatedID), maxVotes)
	}

	outcome := &VoteOutcome{
		Round:        s.currentRound,
		Records:      records,
		Tally:        tally,
		AbstainCount: abstainCount,
		IsTie:        isTie,
		EliminatedID: eliminatedID,
		Summary:      summary,
	}
	s.lastVoteOutcome = outcome
	s.recordVoteOutcomeLocked(outcome)
	s.appendLog(fmt.Sprintf("第 %d 轮投票：%s", s.currentRound, summary))

	goodAlive, evilAlive := s.countAliveByFaction()
	if evilAlive == 0 {
		s.finishGameLocked(
			FactionGood,
			"所有杀手阵营成员（老板与杀手）已被全部放逐，好人阵营获胜！",
			false,
		)
		return
	}
	if s.hasEvilParityWin(goodAlive, evilAlive) {
		s.finishGameLocked(
			FactionEvil,
			fmt.Sprintf("杀手阵营存活人数（%d）已追平或反超好人（%d），杀手阵营获胜！", evilAlive, goodAlive),
			false,
		)
		return
	}

	s.phase = PhaseVoteResult
	s.phaseStartedAt = time.Now().UnixMilli()
	s.setVoiceCue(summary, []string{"投票结果已揭晓。", summary})
}

func (s *Session) handleVoteContinue(playerID string) error {
	if s.phase != PhaseVoteResult {
		return fmt.Errorf("当前不在投票结果阶段")
	}
	if !s.isHost(playerID) {
		return fmt.Errorf("仅房主可以开启下一轮")
	}
	s.currentRound++
	s.enterMingleLocked()
	return nil
}

func (s *Session) finishGameLocked(winner Faction, reason string, friendlyFire bool) {
	s.phase = PhaseGameOver
	s.phaseStartedAt = time.Now().UnixMilli()
	s.winner = winner
	s.winReason = reason
	s.friendlyFireEnd = friendlyFire

	if friendlyFire {
		s.setVoiceCue(reason, []string{
			"惊天乌龙！",
			reason,
			"游戏结束，全员亮牌复盘！",
		})
	} else if winner == FactionGood {
		s.setVoiceCue(reason, []string{
			"游戏结束！好人阵营获得胜利！",
			reason,
		})
	} else {
		s.setVoiceCue(reason, []string{
			"游戏结束！杀手阵营获得胜利！",
			reason,
		})
	}
	s.appendLog("游戏结束：" + reason)
}

// StepBots drives AI bot players automatically after state transitions.
func (s *Session) StepBots() bool {
	s.mu.Lock()
	defer s.mu.Unlock()

	changed := false
	switch s.phase {
	case PhaseBriefing:
		for _, p := range s.players {
			if p.IsBot && !s.briefingReady[p.ID] {
				s.briefingReady[p.ID] = true
				changed = true
			}
		}
		if changed && len(s.briefingReady) >= len(s.players) {
			s.enterMingleLocked()
		}

	case PhaseMingle:
		// Bot Boss marks a random alive civilian as bounty target and occasionally guesses a killer.
		if boss, ok := s.playerMap[s.bossID]; ok && boss.IsBot && s.alive[s.bossID] {
			if s.bossMarkedTarget == "" || !s.alive[s.bossMarkedTarget] {
				goodCandidates := make([]string, 0)
				for _, p := range s.players {
					if s.alive[p.ID] && p.ID != s.bossID && s.roles[p.ID] == RoleCivilian {
						goodCandidates = append(goodCandidates, p.ID)
					}
				}
				if len(goodCandidates) > 0 {
					s.bossMarkedTarget = goodCandidates[s.rng.Intn(len(goodCandidates))]
					changed = true
				}
			}
			// If not yet linked with an alive killer, pick one (with decent chance to find killer).
			if s.linkGuesses[s.bossID] == "" || !s.alive[s.linkGuesses[s.bossID]] {
				aliveKillers := make([]string, 0)
				for _, kid := range s.killerIDs {
					if s.alive[kid] {
						aliveKillers = append(aliveKillers, kid)
					}
				}
				if len(aliveKillers) > 0 && s.rng.Intn(100) < 65 {
					chosen := aliveKillers[s.rng.Intn(len(aliveKillers))]
					s.linkGuesses[s.bossID] = chosen
					if s.linkGuesses[chosen] == s.bossID {
						s.linkedKillers[chosen] = true
					}
					changed = true
				}
			}
		}
		// Bot Killers try to link with Boss.
		for _, kid := range s.killerIDs {
			kp, ok := s.playerMap[kid]
			if !ok || !kp.IsBot || !s.alive[kid] || s.linkedKillers[kid] {
				continue
			}
			if s.linkGuesses[kid] == "" || !s.alive[s.linkGuesses[kid]] {
				if s.alive[s.bossID] && s.rng.Intn(100) < 65 {
					s.linkGuesses[kid] = s.bossID
					if s.linkGuesses[s.bossID] == kid {
						s.linkedKillers[kid] = true
					}
					changed = true
				}
			}
		}

	case PhaseAssassination:
		for _, p := range s.players {
			if !p.IsBot || !s.alive[p.ID] || s.nightSubmitted[p.ID] {
				continue
			}
			if s.roles[p.ID] == RoleKiller {
				target := s.chooseBotKillTargetLocked(p.ID)
				s.killerTargets[p.ID] = target
				s.nightSubmitted[p.ID] = true
			} else {
				s.nightSubmitted[p.ID] = true
			}
			changed = true
		}
		if changed {
			s.checkAssassinationCompleteLocked()
		}

	case PhaseVoting:
		for _, p := range s.players {
			if !p.IsBot || !s.alive[p.ID] {
				continue
			}
			if _, voted := s.votes[p.ID]; voted {
				continue
			}
			s.votes[p.ID] = s.chooseBotVoteTargetLocked(p.ID)
			changed = true
		}
		if changed && len(s.votes) >= len(s.alivePlayerIDs()) {
			s.resolveVoteLocked()
		}
	}
	return changed
}

func (s *Session) chooseBotKillTargetLocked(killerID string) string {
	// If linked with Boss and Boss marked a valid target, follow Boss's order!
	if s.linkedKillers[killerID] && s.bossMarkedTarget != "" && s.alive[s.bossMarkedTarget] && s.bossMarkedTarget != killerID {
		return s.bossMarkedTarget
	}
	// Otherwise pick a random alive other player (keeps hilarious friendly-fire possibility!).
	candidates := make([]string, 0)
	for _, p := range s.players {
		if s.alive[p.ID] && p.ID != killerID {
			// If linked with Boss, never kill Boss!
			if s.linkedKillers[killerID] && p.ID == s.bossID {
				continue
			}
			candidates = append(candidates, p.ID)
		}
	}
	if len(candidates) == 0 {
		return ""
	}
	return candidates[s.rng.Intn(len(candidates))]
}

func (s *Session) chooseBotVoteTargetLocked(voterID string) string {
	role := s.roles[voterID]
	candidates := make([]string, 0)
	for _, p := range s.players {
		if !s.alive[p.ID] || p.ID == voterID {
			continue
		}
		// Linked evil partners avoid voting each other.
		if role == RoleBoss && s.linkedKillers[p.ID] {
			continue
		}
		if role == RoleKiller && s.linkedKillers[voterID] && p.ID == s.bossID {
			continue
		}
		candidates = append(candidates, p.ID)
	}
	if len(candidates) == 0 {
		return ""
	}
	return candidates[s.rng.Intn(len(candidates))]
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

	nightSubmittedIDs := make([]string, 0, len(s.nightSubmitted))
	for id := range s.nightSubmitted {
		nightSubmittedIDs = append(nightSubmittedIDs, id)
	}
	sort.Strings(nightSubmittedIDs)

	votedIDs := make([]string, 0, len(s.votes))
	for id := range s.votes {
		votedIDs = append(votedIDs, id)
	}
	sort.Strings(votedIDs)

	// Build strictly scoped PrivateInfo.
	myRoleID := s.roles[playerID]
	priv := PrivateInfo{
		Role:         GetRoleInfo(myRoleID),
		HasSubmitted: s.nightSubmitted[playerID],
	}
	if target, ok := s.votes[playerID]; ok {
		priv.HasVoted = true
		priv.MyVoteTarget = target
	}

	if myRoleID == RoleBoss || myRoleID == RoleKiller {
		sig := s.signal
		priv.SecretSignal = &sig
		priv.MyLinkGuess = s.linkGuesses[playerID]

		if myRoleID == RoleBoss {
			priv.BossMarkedID = s.bossMarkedTarget
			partners := make([]string, 0)
			for _, kid := range s.killerIDs {
				if s.linkedKillers[kid] {
					partners = append(partners, kid)
				}
			}
			if len(partners) > 0 {
				priv.Linked = true
				priv.LinkedPartner = partners
			}
		} else if myRoleID == RoleKiller {
			if s.linkedKillers[playerID] {
				priv.Linked = true
				priv.LinkedPartner = []string{s.bossID}
				priv.BossMarkedID = s.bossMarkedTarget
			}
			if t, ok := s.killerTargets[playerID]; ok {
				priv.MyNightTarget = t
			}
		}
	}

	var revealedRoles []RevealedRole
	var revealedSignal *SecretSignal
	if s.phase == PhaseGameOver {
		sig := s.signal
		revealedSignal = &sig
		revealedRoles = make([]RevealedRole, 0, len(s.players))
		for _, p := range s.players {
			r := s.roles[p.ID]
			linked := false
			if r == RoleBoss {
				linked = len(s.linkedKillers) > 0
			} else if r == RoleKiller {
				linked = s.linkedKillers[p.ID]
			}
			revealedRoles = append(revealedRoles, RevealedRole{
				PlayerID: p.ID,
				Role:     GetRoleInfo(r),
				Linked:   linked,
			})
		}
	}

	roundHistory := s.roundHistory
	if roundHistory == nil {
		roundHistory = make([]RoundSummary, 0)
	}
	historyLog := s.historyLog
	if historyLog == nil {
		historyLog = make([]string, 0)
	}

	view := PlayerScopedState{
		GameID:            GameID,
		RoomCode:          s.roomCode,
		Phase:             s.phase,
		CurrentRound:      s.currentRound,
		PhaseStartedAt:    s.phaseStartedAt,
		Config:            s.config,
		Players:           playersView,
		AliveCount:        aliveCount,
		MyPrivate:         priv,
		BriefingReadyIDs:  briefingReadyIDs,
		NightSubmittedIDs: nightSubmittedIDs,
		VotedPlayerIDs:    votedIDs,
		LastNightOutcome:  s.lastNightOutcome,
		LastVoteOutcome:   s.lastVoteOutcome,
		RoundHistory:      roundHistory,
		Winner:            s.winner,
		WinReason:         s.winReason,
		FriendlyFireEnd:   s.friendlyFireEnd,
		RevealedSignal:    revealedSignal,
		RevealedRoles:     revealedRoles,
		VoiceCue:          s.voiceCue,
		HistoryLog:        historyLog,
	}
	return json.Marshal(view)
}
