package avalon

import (
	"encoding/json"
	"fmt"
	"math/rand"
	"sort"
	"sync"
	"time"

	"velvetpass/server/internal/engine"
	"velvetpass/server/internal/protocol"
)

const GameID = "avalon"

// Phases of the Avalon state machine.
const (
	PhaseNight          = "night"
	PhaseTeamProposal   = "team_proposal"
	PhaseTeamVote       = "team_vote"
	PhaseVoteResult     = "vote_result"
	PhaseQuestExecution = "quest_execution"
	PhaseQuestResult    = "quest_result"
	PhaseLadyOfLake     = "lady_of_lake"
	PhaseAssassination  = "assassination"
	PhaseGameOver       = "game_over"
)

// Actions accepted from clients.
const (
	ActionNightConfirm       = "night.confirm"
	ActionNightFinish        = "night.finish"
	ActionTeamPropose        = "team.propose"
	ActionTeamVote           = "team.vote"
	ActionVoteContinue       = "vote.continue"
	ActionQuestSubmit        = "quest.submit"
	ActionQuestContinue      = "quest.continue"
	ActionLadyInspect        = "lady.inspect"
	ActionLadyContinue       = "lady.continue"
	ActionAssassinate        = "assassinate"
)

type Engine struct{}

func NewEngine() *Engine { return &Engine{} }

func (e *Engine) ID() string { return GameID }

func (e *Engine) Meta() protocol.GameMeta {
	return protocol.GameMeta{
		ID:             GameID,
		Name:           "阿瓦隆",
		EnglishName:    "The Resistance: Avalon",
		Tagline:        "暗夜推理 · 语音上帝主持 · 5–10 人经典阵营对抗",
		MinPlayers:     5,
		MaxPlayers:     10,
		RecommendedMin: 6,
		RecommendedMax: 8,
		DurationText:   "20–40 分钟",
		Status:         "playable",
	}
}

func (e *Engine) ValidateConfig(playerCount int, rawConfig json.RawMessage) (json.RawMessage, error) {
	cfg := DefaultConfigForCount(playerCount)
	if len(rawConfig) > 0 && string(rawConfig) != "null" {
		var parsed GameConfig
		if err := json.Unmarshal(rawConfig, &parsed); err != nil {
			return nil, fmt.Errorf("阿瓦隆房间配置格式无效")
		}
		if !parsed.UseDefault {
			cfg = parsed
		}
	}
	normalized, _, err := NormalizeAndValidateConfig(playerCount, cfg)
	if err != nil {
		return nil, err
	}
	b, err := json.Marshal(normalized)
	if err != nil {
		return nil, err
	}
	return b, nil
}

func (e *Engine) NewSession(roomCode string, players []protocol.PlayerInfo, rawConfig json.RawMessage) (engine.GameSession, error) {
	cfg := DefaultConfigForCount(len(players))
	if len(rawConfig) > 0 && string(rawConfig) != "null" {
		var parsed GameConfig
		if err := json.Unmarshal(rawConfig, &parsed); err != nil {
			return nil, fmt.Errorf("阿瓦隆房间配置格式无效")
		}
		if !parsed.UseDefault {
			cfg = parsed
		}
	}

	normalizedCfg, _, err := NormalizeAndValidateConfig(len(players), cfg)
	if err != nil {
		return nil, err
	}
	deck, board, err := BuildRoleDeck(len(players), normalizedCfg)
	if err != nil {
		return nil, err
	}
	cfg = normalizedCfg

	copied := make([]protocol.PlayerInfo, len(players))
	copy(copied, players)
	sort.Slice(copied, func(i, j int) bool { return copied[i].Seat < copied[j].Seat })

	rng := newCryptoSeededRand()
	roles := make(map[string]RoleID, len(copied))
	playerMap := make(map[string]protocol.PlayerInfo, len(copied))
	for i, p := range copied {
		roles[p.ID] = deck[i]
		playerMap[p.ID] = p
	}

	leaderIdx := rng.Intn(len(copied))
	ladyHolderID := ""
	ladyUsed := make(map[string]bool)
	if cfg.LadyOfLake && len(copied) >= 5 {
		prevIdx := (leaderIdx - 1 + len(copied)) % len(copied)
		ladyHolderID = copied[prevIdx].ID
		ladyUsed[ladyHolderID] = true
	}

	questResults := make([]QuestOutcome, len(board.Quests))
	for i, q := range board.Quests {
		questResults[i] = QuestOutcome{
			Round:         q.Round,
			TeamSize:      q.TeamSize,
			FailsRequired: q.FailsRequired,
			Status:        "pending",
		}
	}

	nightScript := BuildNightVoiceScript(deck)

	s := &Session{
		roomCode:      roomCode,
		config:        cfg,
		players:       copied,
		playerMap:     playerMap,
		roles:         roles,
		deck:          deck,
		board:         board,
		phase:         PhaseNight,
		currentRound:  1,
		leaderIdx:     leaderIdx,
		rejectCount:   0,
		questOutcomes: questResults,
		nightReady:    make(map[string]bool),
		nightScript:   nightScript,
		teamVotes:     make(map[string]bool),
		questCards:    make(map[string]bool),
		ladyHolderID:  ladyHolderID,
		ladyUsed:      ladyUsed,
		rng:           rng,
		startedAt:     time.Now().UnixMilli(),
	}

	// Bots automatically confirm night phase.
	for _, p := range copied {
		if p.IsBot {
			s.nightReady[p.ID] = true
		}
	}

	s.setVoiceCue(nightScript[0], nightScript)
	s.appendLog("天黑请闭眼，各位骑士正在确认身份。")
	return s, nil
}

type VoiceCue struct {
	ID       int      `json:"id"`
	Text     string   `json:"text"`
	Sequence []string `json:"sequence,omitempty"`
}

type QuestOutcome struct {
	Round         int      `json:"round"`
	TeamSize      int      `json:"teamSize"`
	FailsRequired int      `json:"failsRequired"`
	Status        string   `json:"status"` // "pending" | "success" | "fail"
	FailCount     int      `json:"failCount"`
	SuccessCount  int      `json:"successCount"`
	TeamIDs       []string `json:"teamIds,omitempty"`
}

type VoteRecord struct {
	PlayerID string `json:"playerId"`
	Approve  bool   `json:"approve"`
}

type LadyInspectionResult struct {
	HolderID string  `json:"holderId"`
	TargetID string  `json:"targetId"`
	Faction  Faction `json:"faction"`
}

type RevealedRole struct {
	PlayerID string   `json:"playerId"`
	Role     RoleInfo `json:"role"`
}

type Session struct {
	mu            sync.Mutex
	roomCode      string
	config        GameConfig
	players       []protocol.PlayerInfo
	playerMap     map[string]protocol.PlayerInfo
	roles         map[string]RoleID
	deck          []RoleID
	board         BoardRule
	phase         string
	currentRound  int // 1..5
	leaderIdx     int
	rejectCount   int // 0..5
	questOutcomes []QuestOutcome

	nightReady  map[string]bool
	nightScript []string

	proposedTeam   []string
	teamVotes      map[string]bool
	lastVoteResult []VoteRecord
	lastVotePassed bool

	questCards        map[string]bool // true = success, false = fail
	lastQuestRevealed []bool          // shuffled cards from last quest

	ladyHolderID   string
	ladyUsed       map[string]bool
	lastLadyResult *LadyInspectionResult

	assassinatedID string
	winner         Faction
	winReason      string

	voiceCueSeq int
	voiceCue    VoiceCue
	historyLog  []string
	rng         *rand.Rand
	startedAt   int64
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

func (s *Session) currentLeader() protocol.PlayerInfo {
	return s.players[s.leaderIdx]
}

func (s *Session) currentQuest() QuestSpec {
	return s.board.Quests[s.currentRound-1]
}

func (s *Session) setVoiceCue(text string, sequence []string) {
	s.voiceCueSeq++
	s.voiceCue = VoiceCue{
		ID:       s.voiceCueSeq,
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
	if len(s.historyLog) > 40 {
		s.historyLog = s.historyLog[len(s.historyLog)-40:]
	}
}

func (s *Session) isHost(playerID string) bool {
	if p, ok := s.playerMap[playerID]; ok {
		return p.IsHost
	}
	return false
}

func (s *Session) HandleAction(playerID string, action string, data json.RawMessage) error {
	s.mu.Lock()
	defer s.mu.Unlock()

	if _, ok := s.playerMap[playerID]; !ok {
		return fmt.Errorf("你不在本局玩家列表中")
	}

	switch action {
	case ActionNightConfirm:
		if s.phase != PhaseNight {
			return fmt.Errorf("当前不在夜晚阶段")
		}
		s.nightReady[playerID] = true
		if len(s.nightReady) == len(s.players) {
			s.enterTeamProposalLocked()
		}
		return nil

	case ActionNightFinish:
		if s.phase != PhaseNight {
			return fmt.Errorf("当前不在夜晚阶段")
		}
		if !s.isHost(playerID) {
			return fmt.Errorf("仅房主可以强制结束夜晚")
		}
		s.enterTeamProposalLocked()
		return nil

	case ActionTeamPropose:
		if s.phase != PhaseTeamProposal {
			return fmt.Errorf("当前不在队长组队阶段")
		}
		if s.currentLeader().ID != playerID {
			return fmt.Errorf("只有当前队长 %s 可以提名队员", s.currentLeader().Nickname)
		}
		var req struct {
			TeamIDs []string `json:"teamIds"`
		}
		if err := json.Unmarshal(data, &req); err != nil {
			return fmt.Errorf("无效的提名参数")
		}
		return s.proposeTeamLocked(req.TeamIDs)

	case ActionTeamVote:
		if s.phase != PhaseTeamVote {
			return fmt.Errorf("当前不在投票阶段")
		}
		var req struct {
			Approve bool `json:"approve"`
		}
		if err := json.Unmarshal(data, &req); err != nil {
			return fmt.Errorf("无效的投票参数")
		}
		return s.castTeamVoteLocked(playerID, req.Approve)

	case ActionVoteContinue:
		if s.phase != PhaseVoteResult {
			return fmt.Errorf("当前不在投票结果展示阶段")
		}
		if !s.isHost(playerID) && s.currentLeader().ID != playerID {
			return fmt.Errorf("请等待房主或队长推进流程")
		}
		s.advanceAfterVoteResultLocked()
		return nil

	case ActionQuestSubmit:
		if s.phase != PhaseQuestExecution {
			return fmt.Errorf("当前不在任务执行阶段")
		}
		var req struct {
			Success bool `json:"success"`
		}
		if err := json.Unmarshal(data, &req); err != nil {
			return fmt.Errorf("无效的任务票参数")
		}
		return s.submitQuestCardLocked(playerID, req.Success)

	case ActionQuestContinue:
		if s.phase != PhaseQuestResult {
			return fmt.Errorf("当前不在任务结算展示阶段")
		}
		if !s.isHost(playerID) && s.currentLeader().ID != playerID {
			return fmt.Errorf("请等待房主或队长推进流程")
		}
		s.advanceAfterQuestResultLocked()
		return nil

	case ActionLadyInspect:
		if s.phase != PhaseLadyOfLake {
			return fmt.Errorf("当前不在湖中仙女查验阶段")
		}
		if s.ladyHolderID != playerID {
			return fmt.Errorf("只有湖中仙女持有者可以进行查验")
		}
		if s.lastLadyResult != nil {
			return fmt.Errorf("本轮已完成查验，请确认移交")
		}
		var req struct {
			TargetID string `json:"targetId"`
		}
		if err := json.Unmarshal(data, &req); err != nil {
			return fmt.Errorf("无效的查验目标")
		}
		return s.ladyInspectLocked(playerID, req.TargetID)

	case ActionLadyContinue:
		if s.phase != PhaseLadyOfLake || s.lastLadyResult == nil {
			return fmt.Errorf("尚未完成湖中仙女查验")
		}
		if s.ladyHolderID != playerID && !s.isHost(playerID) {
			return fmt.Errorf("请等待湖中仙女持有者确认移交")
		}
		s.ladyHolderID = s.lastLadyResult.TargetID
		s.ladyUsed[s.ladyHolderID] = true
		s.lastLadyResult = nil
		s.enterNextRoundProposalLocked()
		return nil

	case ActionAssassinate:
		if s.phase != PhaseAssassination {
			return fmt.Errorf("当前不在刺杀阶段")
		}
		if s.roles[playerID] != RoleAssassin {
			return fmt.Errorf("只有刺客可以发动刺杀")
		}
		var req struct {
			TargetID string `json:"targetId"`
		}
		if err := json.Unmarshal(data, &req); err != nil {
			return fmt.Errorf("无效的刺杀目标")
		}
		return s.assassinateLocked(playerID, req.TargetID)

	default:
		return fmt.Errorf("不支持的阿瓦隆操作: %s", action)
	}
}

func (s *Session) enterTeamProposalLocked() {
	s.phase = PhaseTeamProposal
	s.proposedTeam = nil
	s.teamVotes = make(map[string]bool)
	leader := s.currentLeader()
	q := s.currentQuest()
	msg := fmt.Sprintf("第 %d 轮任务开始，请队长 %s 挑选 %d 名队员出征。", q.Round, leader.Nickname, q.TeamSize)
	s.setVoiceCue(msg, nil)
	s.appendLog(msg)
}

func (s *Session) proposeTeamLocked(teamIDs []string) error {
	q := s.currentQuest()
	if len(teamIDs) != q.TeamSize {
		return fmt.Errorf("本轮必须选择 %d 名队员", q.TeamSize)
	}
	seen := make(map[string]bool, len(teamIDs))
	for _, id := range teamIDs {
		if _, ok := s.playerMap[id]; !ok {
			return fmt.Errorf("包含无效的玩家 ID")
		}
		if seen[id] {
			return fmt.Errorf("不能重复选择同一名玩家")
		}
		seen[id] = true
	}

	s.proposedTeam = append([]string(nil), teamIDs...)
	s.teamVotes = make(map[string]bool)
	s.phase = PhaseTeamVote

	names := make([]string, 0, len(teamIDs))
	for _, id := range teamIDs {
		names = append(names, s.playerMap[id].Nickname)
	}
	msg := fmt.Sprintf("队长 %s 提名了 %d 名队员，请全体玩家投票决定是否同意出发。", s.currentLeader().Nickname, len(teamIDs))
	s.setVoiceCue(msg, nil)
	s.appendLog(fmt.Sprintf("队长 %s 提名：%v", s.currentLeader().Nickname, names))
	return nil
}

func (s *Session) castTeamVoteLocked(playerID string, approve bool) error {
	if _, already := s.teamVotes[playerID]; already {
		return fmt.Errorf("你已完成本轮投票")
	}
	s.teamVotes[playerID] = approve

	if len(s.teamVotes) == len(s.players) {
		approveCount := 0
		records := make([]VoteRecord, 0, len(s.players))
		for _, p := range s.players {
			v := s.teamVotes[p.ID]
			if v {
				approveCount++
			}
			records = append(records, VoteRecord{PlayerID: p.ID, Approve: v})
		}
		passed := approveCount > len(s.players)/2
		s.lastVoteResult = records
		s.lastVotePassed = passed
		s.phase = PhaseVoteResult

		if passed {
			s.rejectCount = 0
			msg := fmt.Sprintf("投票通过！%d 票赞成，%d 票反对。出征队伍准备执行第 %d 轮任务。", approveCount, len(s.players)-approveCount, s.currentRound)
			s.setVoiceCue(msg, nil)
			s.appendLog(msg)
		} else {
			s.rejectCount++
			if s.rejectCount >= 5 {
				s.finishGameLocked(FactionEvil, "连续 5 次组队投票未通过，圆桌陷入混乱，红方直接获胜！")
				return nil
			}
			msg := fmt.Sprintf("投票未通过（%d 赞成 %d 反对），已累计否决 %d 次，队长顺延给下一位玩家。", approveCount, len(s.players)-approveCount, s.rejectCount)
			s.setVoiceCue(msg, nil)
			s.appendLog(msg)
		}
	}
	return nil
}

func (s *Session) advanceAfterVoteResultLocked() {
	if s.lastVotePassed {
		s.phase = PhaseQuestExecution
		s.questCards = make(map[string]bool)
		msg := fmt.Sprintf("第 %d 轮任务正式执行，请出征队员秘密打出任务牌。", s.currentRound)
		s.setVoiceCue(msg, nil)
	} else {
		s.leaderIdx = (s.leaderIdx + 1) % len(s.players)
		s.enterTeamProposalLocked()
	}
}

func (s *Session) submitQuestCardLocked(playerID string, success bool) error {
	onTeam := false
	for _, id := range s.proposedTeam {
		if id == playerID {
			onTeam = true
			break
		}
	}
	if !onTeam {
		return fmt.Errorf("你不在本轮出征队伍中")
	}
	if _, already := s.questCards[playerID]; already {
		return fmt.Errorf("你已提交本轮任务牌")
	}
	// Official rule: Good faction players MUST play Success.
	if GetRoleInfo(s.roles[playerID]).Faction == FactionGood && !success {
		return fmt.Errorf("好人阵营只能打出「任务成功」")
	}

	s.questCards[playerID] = success
	if len(s.questCards) == len(s.proposedTeam) {
		cards := make([]bool, 0, len(s.questCards))
		fails := 0
		for _, ok := range s.questCards {
			cards = append(cards, ok)
			if !ok {
				fails++
			}
		}
		s.rng.Shuffle(len(cards), func(i, j int) {
			cards[i], cards[j] = cards[j], cards[i]
		})
		s.lastQuestRevealed = cards

		q := s.currentQuest()
		questFailed := fails >= q.FailsRequired
		outcome := &s.questOutcomes[s.currentRound-1]
		outcome.FailCount = fails
		outcome.SuccessCount = len(cards) - fails
		outcome.TeamIDs = append([]string(nil), s.proposedTeam...)
		if questFailed {
			outcome.Status = "fail"
		} else {
			outcome.Status = "success"
		}

		s.phase = PhaseQuestResult
		var msg string
		if questFailed {
			msg = fmt.Sprintf("第 %d 轮任务失败！共出现 %d 张失败票。", q.Round, fails)
		} else {
			msg = fmt.Sprintf("第 %d 轮任务成功！共出现 %d 张失败票。", q.Round, fails)
		}
		s.setVoiceCue(msg, nil)
		s.appendLog(msg)
	}
	return nil
}

func (s *Session) advanceAfterQuestResultLocked() {
	goodWins, evilWins := s.countQuestScores()
	if evilWins >= 3 {
		s.finishGameLocked(FactionEvil, "红方成功破坏了三次任务，邪恶阵营获胜！")
		return
	}
	if goodWins >= 3 {
		hasMerlin := false
		hasAssassin := false
		assassinName := "刺客"
		for _, p := range s.players {
			if s.roles[p.ID] == RoleMerlin {
				hasMerlin = true
			}
			if s.roles[p.ID] == RoleAssassin {
				hasAssassin = true
				assassinName = p.Nickname
			}
		}
		if hasMerlin && hasAssassin {
			s.phase = PhaseAssassination
			msg := fmt.Sprintf("蓝方已完成三次任务！现在进入刺杀阶段，请刺客 %s 亮明身份并指认梅林！", assassinName)
			s.setVoiceCue(msg, nil)
			s.appendLog(msg)
			return
		}
		s.finishGameLocked(FactionGood, "蓝方成功完成三次任务，正义阵营获胜！")
		return
	}

	// Trigger Lady of the Lake after Quests 2, 3, and 4 if enabled.
	if s.config.LadyOfLake && s.ladyHolderID != "" && (s.currentRound == 2 || s.currentRound == 3 || s.currentRound == 4) {
		if s.hasEligibleLadyTarget() {
			s.phase = PhaseLadyOfLake
			s.lastLadyResult = nil
			holder := s.playerMap[s.ladyHolderID]
			msg := fmt.Sprintf("湖中仙女发动！请 %s 选择一名从未持有过湖中仙女的玩家查验其阵营。", holder.Nickname)
			s.setVoiceCue(msg, nil)
			s.appendLog(msg)
			return
		}
	}

	s.enterNextRoundProposalLocked()
}

func (s *Session) hasEligibleLadyTarget() bool {
	for _, p := range s.players {
		if !s.ladyUsed[p.ID] {
			return true
		}
	}
	return false
}

func (s *Session) ladyInspectLocked(holderID, targetID string) error {
	if targetID == holderID {
		return fmt.Errorf("不能查验自己")
	}
	if _, ok := s.playerMap[targetID]; !ok {
		return fmt.Errorf("无效的查验目标")
	}
	if s.ladyUsed[targetID] {
		return fmt.Errorf("该玩家已经持有过湖中仙女，无法再次查验")
	}
	faction := GetRoleInfo(s.roles[targetID]).Faction
	s.lastLadyResult = &LadyInspectionResult{
		HolderID: holderID,
		TargetID: targetID,
		Faction:  faction,
	}
	msg := fmt.Sprintf("%s 使用湖中仙女查验了 %s 的阵营。", s.playerMap[holderID].Nickname, s.playerMap[targetID].Nickname)
	s.setVoiceCue(msg, nil)
	s.appendLog(msg)
	return nil
}

func (s *Session) enterNextRoundProposalLocked() {
	s.currentRound++
	s.leaderIdx = (s.leaderIdx + 1) % len(s.players)
	s.enterTeamProposalLocked()
}

func (s *Session) assassinateLocked(assassinID, targetID string) error {
	if targetID == assassinID {
		return fmt.Errorf("刺客不能刺杀自己")
	}
	target, ok := s.playerMap[targetID]
	if !ok {
		return fmt.Errorf("无效的刺杀目标")
	}
	s.assassinatedID = targetID
	if s.roles[targetID] == RoleMerlin {
		s.finishGameLocked(FactionEvil, fmt.Sprintf("刺客精准刺杀了梅林（%s），红方惊天逆转获胜！", target.Nickname))
	} else {
		s.finishGameLocked(FactionGood, fmt.Sprintf("刺客刺杀了 %s（%s），梅林成功隐藏，蓝方正义获胜！", target.Nickname, GetRoleInfo(s.roles[targetID]).Name))
	}
	return nil
}

func (s *Session) finishGameLocked(winner Faction, reason string) {
	s.phase = PhaseGameOver
	s.winner = winner
	s.winReason = reason
	s.setVoiceCue("游戏结束！"+reason, nil)
	s.appendLog("终局：" + reason)
}

func (s *Session) countQuestScores() (good int, evil int) {
	for _, q := range s.questOutcomes {
		if q.Status == "success" {
			good++
		} else if q.Status == "fail" {
			evil++
		}
	}
	return good, evil
}

// StepBots drives AI bot players smoothly one step per tick.
func (s *Session) StepBots() bool {
	s.mu.Lock()
	defer s.mu.Unlock()

	switch s.phase {
	case PhaseTeamProposal:
		leader := s.currentLeader()
		if !leader.IsBot {
			return false
		}
		q := s.currentQuest()
		// Bot leader always includes itself + random other players.
		candidates := make([]string, 0, len(s.players)-1)
		for _, p := range s.players {
			if p.ID != leader.ID {
				candidates = append(candidates, p.ID)
			}
		}
		s.rng.Shuffle(len(candidates), func(i, j int) { candidates[i], candidates[j] = candidates[j], candidates[i] })
		team := append([]string{leader.ID}, candidates[:q.TeamSize-1]...)
		_ = s.proposeTeamLocked(team)
		return true

	case PhaseTeamVote:
		for _, p := range s.players {
			if !p.IsBot {
				continue
			}
			if _, voted := s.teamVotes[p.ID]; voted {
				continue
			}
			// Bots tend to approve (75%), and always approve on 4th rejection to avoid instant loss.
			approve := s.rejectCount >= 3 || s.rng.Float64() < 0.75
			_ = s.castTeamVoteLocked(p.ID, approve)
			return true
		}

	case PhaseQuestExecution:
		for _, id := range s.proposedTeam {
			p := s.playerMap[id]
			if !p.IsBot {
				continue
			}
			if _, submitted := s.questCards[id]; submitted {
				continue
			}
			faction := GetRoleInfo(s.roles[id]).Faction
			success := true
			if faction == FactionEvil {
				// Evil bots play fail 80% of the time.
				success = s.rng.Float64() > 0.80
			}
			_ = s.submitQuestCardLocked(id, success)
			return true
		}

	case PhaseLadyOfLake:
		holder := s.playerMap[s.ladyHolderID]
		if !holder.IsBot {
			return false
		}
		if s.lastLadyResult == nil {
			for _, p := range s.players {
				if !s.ladyUsed[p.ID] && p.ID != holder.ID {
					_ = s.ladyInspectLocked(holder.ID, p.ID)
					return true
				}
			}
		} else {
			s.ladyHolderID = s.lastLadyResult.TargetID
			s.ladyUsed[s.ladyHolderID] = true
			s.lastLadyResult = nil
			s.enterNextRoundProposalLocked()
			return true
		}

	case PhaseAssassination:
		for _, p := range s.players {
			if s.roles[p.ID] == RoleAssassin && p.IsBot {
				var goodTargets []string
				for _, cand := range s.players {
					if GetRoleInfo(s.roles[cand.ID]).Faction == FactionGood {
						goodTargets = append(goodTargets, cand.ID)
					}
				}
				if len(goodTargets) > 0 {
					target := goodTargets[s.rng.Intn(len(goodTargets))]
					_ = s.assassinateLocked(p.ID, target)
					return true
				}
			}
		}
	}

	return false
}

// PlayerScopedState is the JSON payload tailored strictly for viewerID.
type PlayerScopedState struct {
	GameID           string                `json:"gameId"`
	RoomCode         string                `json:"roomCode"`
	Phase            string                `json:"phase"`
	CurrentRound     int                   `json:"currentRound"`
	LeaderID         string                `json:"leaderId"`
	RejectCount      int                   `json:"rejectCount"`
	Quests           []QuestOutcome        `json:"quests"`
	Players          []protocol.PlayerInfo `json:"players"`
	Config           GameConfig            `json:"config"`
	MyRole           RoleInfo              `json:"myRole"`
	MyVision         []VisionHint          `json:"myVision"`
	NightReadyIDs    []string              `json:"nightReadyIds"`
	NightScript      []string              `json:"nightScript"`
	ProposedTeamIDs  []string              `json:"proposedTeamIds"`
	VotedPlayerIDs   []string              `json:"votedPlayerIds"`
	LastVoteResult   []VoteRecord          `json:"lastVoteResult,omitempty"`
	LastVotePassed   bool                  `json:"lastVotePassed"`
	QuestSubmittedIDs []string             `json:"questSubmittedIds"`
	LastQuestCards   []bool                `json:"lastQuestCards,omitempty"`
	LadyHolderID     string                `json:"ladyHolderId,omitempty"`
	LadyUsedIDs      []string              `json:"ladyUsedIds,omitempty"`
	MyLadyResult     *LadyInspectionResult `json:"myLadyResult,omitempty"`
	AssassinID       string                `json:"assassinId,omitempty"`
	AssassinatedID   string                `json:"assassinatedId,omitempty"`
	Winner           Faction               `json:"winner,omitempty"`
	WinReason        string                `json:"winReason,omitempty"`
	RevealedRoles    []RevealedRole        `json:"revealedRoles,omitempty"`
	VoiceCue         VoiceCue              `json:"voiceCue"`
	HistoryLog       []string              `json:"historyLog"`
}

func (s *Session) StateForPlayer(playerID string) (json.RawMessage, error) {
	s.mu.Lock()
	defer s.mu.Unlock()

	nightReadyIDs := make([]string, 0, len(s.nightReady))
	for id := range s.nightReady {
		nightReadyIDs = append(nightReadyIDs, id)
	}
	votedIDs := make([]string, 0, len(s.teamVotes))
	for id := range s.teamVotes {
		votedIDs = append(votedIDs, id)
	}
	questSubIDs := make([]string, 0, len(s.questCards))
	for id := range s.questCards {
		questSubIDs = append(questSubIDs, id)
	}
	ladyUsedIDs := make([]string, 0, len(s.ladyUsed))
	for id := range s.ladyUsed {
		ladyUsedIDs = append(ladyUsedIDs, id)
	}

	var myLadyResult *LadyInspectionResult
	if s.lastLadyResult != nil && s.lastLadyResult.HolderID == playerID {
		cp := *s.lastLadyResult
		myLadyResult = &cp
	}

	assassinID := ""
	if s.phase == PhaseAssassination || s.phase == PhaseGameOver {
		for _, p := range s.players {
			if s.roles[p.ID] == RoleAssassin {
				assassinID = p.ID
				break
			}
		}
	}

	var revealed []RevealedRole
	if s.phase == PhaseGameOver {
		revealed = make([]RevealedRole, 0, len(s.players))
		for _, p := range s.players {
			revealed = append(revealed, RevealedRole{
				PlayerID: p.ID,
				Role:     GetRoleInfo(s.roles[p.ID]),
			})
		}
	}

	view := PlayerScopedState{
		GameID:            GameID,
		RoomCode:          s.roomCode,
		Phase:             s.phase,
		CurrentRound:      s.currentRound,
		LeaderID:          s.currentLeader().ID,
		RejectCount:       s.rejectCount,
		Quests:            s.questOutcomes,
		Players:           s.players,
		Config:            s.config,
		MyRole:            GetRoleInfo(s.roles[playerID]),
		MyVision:          ComputeVision(playerID, s.roles),
		NightReadyIDs:     nightReadyIDs,
		NightScript:       s.nightScript,
		ProposedTeamIDs:   s.proposedTeam,
		VotedPlayerIDs:    votedIDs,
		LastVoteResult:    s.lastVoteResult,
		LastVotePassed:    s.lastVotePassed,
		QuestSubmittedIDs: questSubIDs,
		LastQuestCards:    s.lastQuestRevealed,
		LadyHolderID:      s.ladyHolderID,
		LadyUsedIDs:       ladyUsedIDs,
		MyLadyResult:      myLadyResult,
		AssassinID:        assassinID,
		AssassinatedID:    s.assassinatedID,
		Winner:            s.winner,
		WinReason:         s.winReason,
		RevealedRoles:     revealed,
		VoiceCue:          s.voiceCue,
		HistoryLog:        s.historyLog,
	}
	return json.Marshal(view)
}
