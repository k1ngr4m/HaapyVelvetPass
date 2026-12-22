package foolkiller

import (
	"encoding/json"
	"fmt"
	"testing"

	"velvetpass/server/internal/protocol"
)

func makeTestPlayers(n int, botFrom int) []protocol.PlayerInfo {
	players := make([]protocol.PlayerInfo, n)
	for i := 0; i < n; i++ {
		players[i] = protocol.PlayerInfo{
			ID:       fmt.Sprintf("p%d", i+1),
			Nickname: fmt.Sprintf("玩家%d", i+1),
			AvatarID: "crown",
			Seat:     i + 1,
			IsHost:   i == 0,
			IsBot:    botFrom > 0 && i >= botFrom,
		}
	}
	return players
}

func decodeState(t *testing.T, s *Session, playerID string) PlayerScopedState {
	t.Helper()
	raw, err := s.StateForPlayer(playerID)
	if err != nil {
		t.Fatalf("StateForPlayer(%s) error: %v", playerID, err)
	}
	var st PlayerScopedState
	if err := json.Unmarshal(raw, &st); err != nil {
		t.Fatalf("unmarshal state error: %v", err)
	}
	return st
}

func TestConfigValidation(t *testing.T) {
	eng := NewEngine()

	// 4 players with 1 killer -> valid
	if _, err := eng.ValidateConfig(4, json.RawMessage(`{"playerCount":4,"killerCount":1,"mingleSeconds":60,"discussSeconds":120}`)); err != nil {
		t.Fatalf("expected 4p 1killer valid, got %v", err)
	}
	// 3 players -> invalid
	if _, err := eng.ValidateConfig(3, nil); err == nil {
		t.Fatalf("expected 3p invalid")
	}
	// 7 players with 2 killers -> invalid
	if _, err := eng.ValidateConfig(7, json.RawMessage(`{"playerCount":7,"killerCount":2}`)); err == nil {
		t.Fatalf("expected 7p 2killers invalid")
	}
	// 8 players with 2 killers -> valid
	if _, err := eng.ValidateConfig(8, json.RawMessage(`{"playerCount":8,"killerCount":2,"mingleSeconds":90,"discussSeconds":150}`)); err != nil {
		t.Fatalf("expected 8p 2killers valid, got %v", err)
	}
}

func TestDoubleBlindLinkAndPrivacyIsolation(t *testing.T) {
	eng := NewEngine()
	players := makeTestPlayers(6, 0)
	sessRaw, err := eng.NewSession("ROOM01", players, nil)
	if err != nil {
		t.Fatalf("NewSession error: %v", err)
	}
	s := sessRaw.(*Session)

	bossID := s.bossID
	killerID := s.killerIDs[0]
	var civID string
	for _, p := range players {
		if s.roles[p.ID] == RoleCivilian {
			civID = p.ID
			break
		}
	}

	// Verify civilian never sees secret signal or evil info.
	rawCiv, err := s.StateForPlayer(civID)
	if err != nil {
		t.Fatalf("StateForPlayer(%s) error: %v", civID, err)
	}
	var rawMap map[string]any
	if err := json.Unmarshal(rawCiv, &rawMap); err != nil {
		t.Fatalf("unmarshal raw map error: %v", err)
	}
	for _, field := range []string{"players", "briefingReadyIds", "nightSubmittedIds", "votedPlayerIds", "roundHistory", "historyLog"} {
		if _, ok := rawMap[field].([]any); !ok {
			t.Fatalf("expected JSON field %q to be a non-null array, got %#v", field, rawMap[field])
		}
	}

	civState := decodeState(t, s, civID)
	if civState.MyPrivate.SecretSignal != nil {
		t.Fatalf("civilian should not see secretSignal")
	}
	bossState := decodeState(t, s, bossID)
	killerState := decodeState(t, s, killerID)
	if bossState.MyPrivate.SecretSignal == nil || killerState.MyPrivate.SecretSignal == nil {
		t.Fatalf("boss and killer must see secretSignal")
	}
	if bossState.MyPrivate.SecretSignal.ID != killerState.MyPrivate.SecretSignal.ID {
		t.Fatalf("boss and killer must share the same secretSignal")
	}
	if bossState.MyPrivate.Linked || killerState.MyPrivate.Linked {
		t.Fatalf("boss and killer should start unlinked")
	}

	// Host skips briefing -> mingle.
	if err := s.HandleAction("p1", ActionBriefingFinish, nil); err != nil {
		t.Fatalf("briefing.finish error: %v", err)
	}

	// Boss marks civilian before linking: killer should NOT see marked target yet.
	markPayload, _ := json.Marshal(map[string]string{"targetId": civID})
	if err := s.HandleAction(bossID, ActionMingleMarkTarget, markPayload); err != nil {
		t.Fatalf("mingle.mark_target error: %v", err)
	}
	killerState = decodeState(t, s, killerID)
	if killerState.MyPrivate.BossMarkedID != "" {
		t.Fatalf("unlinked killer must not see bossMarkedTargetId")
	}

	// Boss guesses killer, killer guesses boss -> mutual link!
	bossGuess, _ := json.Marshal(map[string]string{"targetId": killerID})
	killerGuess, _ := json.Marshal(map[string]string{"targetId": bossID})
	if err := s.HandleAction(bossID, ActionMingleLink, bossGuess); err != nil {
		t.Fatalf("boss link error: %v", err)
	}
	if err := s.HandleAction(killerID, ActionMingleLink, killerGuess); err != nil {
		t.Fatalf("killer link error: %v", err)
	}

	bossState = decodeState(t, s, bossID)
	killerState = decodeState(t, s, killerID)
	if !bossState.MyPrivate.Linked || !killerState.MyPrivate.Linked {
		t.Fatalf("boss and killer should be linked after mutual selection")
	}
	if killerState.MyPrivate.BossMarkedID != civID {
		t.Fatalf("linked killer should see bossMarkedTargetId=%s, got %s", civID, killerState.MyPrivate.BossMarkedID)
	}
}

func TestFriendlyFireBossImmediateGoodWin(t *testing.T) {
	eng := NewEngine()
	players := makeTestPlayers(6, 0)
	sessRaw, err := eng.NewSession("ROOM02", players, nil)
	if err != nil {
		t.Fatalf("NewSession error: %v", err)
	}
	s := sessRaw.(*Session)

	_ = s.HandleAction("p1", ActionBriefingFinish, nil)
	_ = s.HandleAction("p1", ActionMingleFinish, nil)

	// Killer kills Boss!
	killPayload, _ := json.Marshal(map[string]string{"targetId": s.bossID})
	if err := s.HandleAction(s.killerIDs[0], ActionAssassinationAct, killPayload); err != nil {
		t.Fatalf("killer act error: %v", err)
	}
	for _, p := range players {
		if p.ID != s.killerIDs[0] {
			if err := s.HandleAction(p.ID, ActionAssassinationCover, nil); err != nil {
				t.Fatalf("cover error for %s: %v", p.ID, err)
			}
		}
	}

	st := decodeState(t, s, "p1")
	if st.Phase != PhaseGameOver {
		t.Fatalf("expected game_over on friendly fire, got %s", st.Phase)
	}
	if st.Winner != FactionGood || !st.FriendlyFireEnd {
		t.Fatalf("expected good win with friendlyFireEnd=true, got winner=%s friendlyFire=%v", st.Winner, st.FriendlyFireEnd)
	}
	if len(st.RevealedRoles) != len(players) {
		t.Fatalf("expected revealed roles on game_over")
	}
}

func TestTieVoteAndFullVictoryFlows(t *testing.T) {
	eng := NewEngine()
	players := makeTestPlayers(6, 0)
	sessRaw, err := eng.NewSession("ROOM03", players, nil)
	if err != nil {
		t.Fatalf("NewSession error: %v", err)
	}
	s := sessRaw.(*Session)

	var civs []string
	for _, p := range players {
		if s.roles[p.ID] == RoleCivilian {
			civs = append(civs, p.ID)
		}
	}

	// Round 1: empty kill -> discussion -> tie vote (no elimination) -> Round 2.
	_ = s.HandleAction("p1", ActionBriefingFinish, nil)
	_ = s.HandleAction("p1", ActionMingleFinish, nil)
	_ = s.HandleAction(s.killerIDs[0], ActionAssassinationAct, json.RawMessage(`{"targetId":""}`))
	for _, p := range players {
		if p.ID != s.killerIDs[0] {
			_ = s.HandleAction(p.ID, ActionAssassinationCover, nil)
		}
	}
	if s.phase != PhaseNightResult {
		t.Fatalf("expected night_result, got %s", s.phase)
	}
	_ = s.HandleAction("p1", ActionNightResultContinue, nil)
	_ = s.HandleAction("p1", ActionDiscussionStartVote, nil)

	// 3 votes for civs[0], 3 votes for civs[1] -> tie!
	for i, p := range players {
		target := civs[0]
		if i >= 3 {
			target = civs[1]
		}
		payload, _ := json.Marshal(map[string]string{"targetId": target})
		if err := s.HandleAction(p.ID, ActionVoteSubmit, payload); err != nil {
			t.Fatalf("vote submit error: %v", err)
		}
	}
	st := decodeState(t, s, "p1")
	if st.Phase != PhaseVoteResult || st.LastVoteOutcome == nil || !st.LastVoteOutcome.IsTie || st.LastVoteOutcome.EliminatedID != "" {
		t.Fatalf("expected tie vote with no elimination, got phase=%s outcome=%+v", st.Phase, st.LastVoteOutcome)
	}

	// Continue to Round 2: kill civs[0] (now 3 good vs 2 evil), then vote out civs[1] (now 2 good vs 2 evil -> evil wins!).
	if err := s.HandleAction("p1", ActionVoteContinue, nil); err != nil {
		t.Fatalf("vote.continue error: %v", err)
	}
	if s.currentRound != 2 || s.phase != PhaseMingle {
		t.Fatalf("expected round 2 mingle, got round=%d phase=%s", s.currentRound, s.phase)
	}

	_ = s.HandleAction("p1", ActionMingleFinish, nil)
	killCiv0, _ := json.Marshal(map[string]string{"targetId": civs[0]})
	_ = s.HandleAction(s.killerIDs[0], ActionAssassinationAct, killCiv0)
	for _, p := range players {
		if p.ID != s.killerIDs[0] {
			_ = s.HandleAction(p.ID, ActionAssassinationCover, nil)
		}
	}
	_ = s.HandleAction("p1", ActionNightResultContinue, nil)
	_ = s.HandleAction("p1", ActionDiscussionStartVote, nil)

	voteCiv1, _ := json.Marshal(map[string]string{"targetId": civs[1]})
	for _, p := range players {
		if s.alive[p.ID] {
			_ = s.HandleAction(p.ID, ActionVoteSubmit, voteCiv1)
		}
	}

	st = decodeState(t, s, "p1")
	if st.Phase != PhaseGameOver || st.Winner != FactionEvil {
		t.Fatalf("expected evil win at 2v2 parity, got phase=%s winner=%s", st.Phase, st.Winner)
	}
}

func TestBotSimulationRunsToCompletion(t *testing.T) {
	eng := NewEngine()
	players := makeTestPlayers(6, 1) // p1 is human host, p2..p6 are bots
	sessRaw, err := eng.NewSession("ROOM04", players, nil)
	if err != nil {
		t.Fatalf("NewSession error: %v", err)
	}
	s := sessRaw.(*Session)

	_ = s.HandleAction("p1", ActionBriefingConfirm, nil)
	s.StepBots()

	for guard := 0; guard < 40 && s.phase != PhaseGameOver; guard++ {
		switch s.phase {
		case PhaseMingle:
			s.StepBots()
			_ = s.HandleAction("p1", ActionMingleFinish, nil)
		case PhaseAssassination:
			s.StepBots()
			if s.phase == PhaseAssassination && s.alive["p1"] && !s.nightSubmitted["p1"] {
				if s.roles["p1"] == RoleKiller {
					_ = s.HandleAction("p1", ActionAssassinationAct, json.RawMessage(`{"targetId":""}`))
				} else {
					_ = s.HandleAction("p1", ActionAssassinationCover, nil)
				}
			}
		case PhaseNightResult:
			_ = s.HandleAction("p1", ActionNightResultContinue, nil)
		case PhaseDiscussion:
			_ = s.HandleAction("p1", ActionDiscussionStartVote, nil)
		case PhaseVoting:
			s.StepBots()
			if s.phase == PhaseVoting && s.alive["p1"] {
				_ = s.HandleAction("p1", ActionVoteSubmit, json.RawMessage(`{"targetId":""}`))
			}
		case PhaseVoteResult:
			_ = s.HandleAction("p1", ActionVoteContinue, nil)
		}
	}

	if s.phase != PhaseGameOver {
		t.Fatalf("bot simulation did not finish within 40 steps, stuck at phase=%s round=%d", s.phase, s.currentRound)
	}
}
