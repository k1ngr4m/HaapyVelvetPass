package foolkiller

import (
	"encoding/json"
	"fmt"
	"testing"
	"time"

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

func advanceBriefingClock(s *Session, seconds int) {
	base := time.UnixMilli(s.phaseStartedAt)
	s.nowFunc = func() time.Time {
		return base.Add(time.Duration(seconds) * time.Second)
	}
}

func TestConfigValidation(t *testing.T) {
	eng := NewEngine()

	// 4 players -> invalid (need at least 5 players for 3 good targets)
	if _, err := eng.ValidateConfig(4, nil); err == nil {
		t.Fatalf("expected 4p invalid")
	}
	// 5 players -> valid, normalized to 1 killer, 4 bullets, 3 target kills
	raw, err := eng.ValidateConfig(5, json.RawMessage(`{"playerCount":5,"killerCount":2}`))
	if err != nil {
		t.Fatalf("expected 5p valid, got %v", err)
	}
	var cfg GameConfig
	if err := json.Unmarshal(raw, &cfg); err != nil {
		t.Fatalf("unmarshal normalized config error: %v", err)
	}
	if cfg.PlayerCount != 5 || cfg.KillerCount != 1 || cfg.TotalBullets != 4 || cfg.TargetKills != 3 {
		t.Fatalf("unexpected normalized config: %+v", cfg)
	}
	// 11 players -> invalid
	if _, err := eng.ValidateConfig(11, nil); err == nil {
		t.Fatalf("expected 11p invalid")
	}
}

func TestBriefingLockAndPrivacyIsolation(t *testing.T) {
	eng := NewEngine()
	players := makeTestPlayers(5, 0)
	sessRaw, err := eng.NewSession("ROOM01", players, nil)
	if err != nil {
		t.Fatalf("NewSession error: %v", err)
	}
	s := sessRaw.(*Session)

	bossID := s.bossID
	killerID := s.killerID
	var civID string
	for _, p := range players {
		if s.roles[p.ID] == RoleCivilian {
			civID = p.ID
			break
		}
	}

	// Verify non-null JSON arrays for strict clients (iOS Codable).
	rawCiv, err := s.StateForPlayer(civID)
	if err != nil {
		t.Fatalf("StateForPlayer error: %v", err)
	}
	var rawMap map[string]any
	if err := json.Unmarshal(rawCiv, &rawMap); err != nil {
		t.Fatalf("unmarshal raw map error: %v", err)
	}
	for _, field := range []string{"players", "briefingReadyIds", "votedPlayerIds", "shotHistory", "historyLog"} {
		if _, ok := rawMap[field].([]any); !ok {
			t.Fatalf("expected JSON field %q to be a non-null array, got %#v", field, rawMap[field])
		}
	}

	// Verify privacy isolation:
	// - Civilian sees neither secretSignal nor currentTargetId
	// - Killer sees secretSignal, NEVER currentTargetId
	// - Boss sees both secretSignal and currentTargetId (which must be a civilian)
	civState := decodeState(t, s, civID)
	if civState.MyPrivate.SecretSignal != nil || civState.MyPrivate.CurrentTargetID != "" {
		t.Fatalf("civilian leaked secret info: %+v", civState.MyPrivate)
	}
	killerState := decodeState(t, s, killerID)
	if killerState.MyPrivate.SecretSignal == nil {
		t.Fatalf("killer must see secretSignal")
	}
	if killerState.MyPrivate.CurrentTargetID != "" {
		t.Fatalf("killer must not see boss currentTargetId")
	}
	bossState := decodeState(t, s, bossID)
	if bossState.MyPrivate.SecretSignal == nil || bossState.MyPrivate.SecretSignal.ID != killerState.MyPrivate.SecretSignal.ID {
		t.Fatalf("boss and killer must share the same secretSignal")
	}
	if bossState.MyPrivate.CurrentTargetID == "" || s.roles[bossState.MyPrivate.CurrentTargetID] != RoleCivilian {
		t.Fatalf("boss initial target must be a civilian, got %q", bossState.MyPrivate.CurrentTargetID)
	}

	// Mandatory 5-second lock: confirming at t=2s must fail.
	advanceBriefingClock(s, 2)
	if err := s.HandleAction("p1", ActionBriefingConfirm, nil); err == nil {
		t.Fatalf("expected briefing.confirm before 5s to fail")
	}
	if err := s.HandleAction("p1", ActionBriefingFinish, nil); err == nil {
		t.Fatalf("expected briefing.finish before 5s to fail")
	}

	// After 5 seconds, all players can confirm and transition to mission.
	advanceBriefingClock(s, 5)
	for _, p := range players {
		if err := s.HandleAction(p.ID, ActionBriefingConfirm, nil); err != nil {
			t.Fatalf("confirm failed for %s: %v", p.ID, err)
		}
	}
	st := decodeState(t, s, bossID)
	if st.Phase != PhaseMission || st.BulletsLeft != 4 || st.SuccessfulKills != 0 {
		t.Fatalf("expected mission phase with 4 bullets and 0 kills, got phase=%s bullets=%d kills=%d", st.Phase, st.BulletsLeft, st.SuccessfulKills)
	}
}

func TestMissThenThreeKillsAndVotingFlows(t *testing.T) {
	runFlow := func(t *testing.T, voteMode string, wantWinner Faction) {
		t.Helper()
		eng := NewEngine()
		players := makeTestPlayers(6, 0) // 1 boss + 1 killer + 4 civilians
		sessRaw, err := eng.NewSession("ROOM02", players, nil)
		if err != nil {
			t.Fatalf("NewSession error: %v", err)
		}
		s := sessRaw.(*Session)
		advanceBriefingClock(s, 6)
		if err := s.HandleAction("p1", ActionBriefingFinish, nil); err != nil {
			t.Fatalf("briefing.finish error: %v", err)
		}

		// Pick a wrong civilian (not boss, not currentTargetID) to miss on shot 1.
		wrongCiv := ""
		for _, p := range players {
			if s.roles[p.ID] == RoleCivilian && p.ID != s.currentTargetID {
				wrongCiv = p.ID
				break
			}
		}
		origTarget := s.currentTargetID
		rawMiss, _ := json.Marshal(map[string]string{"targetId": wrongCiv})
		if err := s.HandleAction(s.killerID, ActionMissionShoot, rawMiss); err != nil {
			t.Fatalf("miss shoot error: %v", err)
		}

		st := decodeState(t, s, s.bossID)
		if st.Phase != PhaseBossPick || st.BulletsLeft != 3 || st.SuccessfulKills != 0 {
			t.Fatalf("after miss expected boss_pick with 3 bullets 0 kills, got phase=%s bullets=%d kills=%d", st.Phase, st.BulletsLeft, st.SuccessfulKills)
		}
		if !s.alive[wrongCiv] {
			t.Fatalf("wrongly shot civilian must remain alive")
		}

		// Boss can re-select the same target (origTarget) after a miss!
		rawPickSame, _ := json.Marshal(map[string]string{"targetId": origTarget})
		if err := s.HandleAction(s.bossID, ActionBossSelectTarget, rawPickSame); err != nil {
			t.Fatalf("boss re-select same target error: %v", err)
		}
		st = decodeState(t, s, s.bossID)
		if st.Phase != PhaseMission || st.WakeUpAt == 0 {
			t.Fatalf("expected mission with wakeUpAt > 0 after boss_pick, got phase=%s wakeUpAt=%d", st.Phase, st.WakeUpAt)
		}

		// Now land 3 consecutive accurate shots (bullets 3 -> 2 -> 1 -> 0).
		eliminatedCivs := make([]string, 0, 3)
		for hitIdx := 1; hitIdx <= 3; hitIdx++ {
			target := s.currentTargetID
			rawHit, _ := json.Marshal(map[string]string{"targetId": target})
			if err := s.HandleAction(s.killerID, ActionMissionShoot, rawHit); err != nil {
				t.Fatalf("hit %d shoot error: %v", hitIdx, err)
			}
			eliminatedCivs = append(eliminatedCivs, target)
			if s.alive[target] {
				t.Fatalf("hit target %s must be eliminated", target)
			}
			if hitIdx < 3 {
				if s.phase != PhaseBossPick {
					t.Fatalf("after hit %d expected boss_pick, got %s", hitIdx, s.phase)
				}
				// Boss picks next alive civilian.
				nextTarget := ""
				for _, p := range players {
					if s.roles[p.ID] == RoleCivilian && s.alive[p.ID] {
						nextTarget = p.ID
						break
					}
				}
				rawPick, _ := json.Marshal(map[string]string{"targetId": nextTarget})
				if err := s.HandleAction(s.bossID, ActionBossSelectTarget, rawPick); err != nil {
					t.Fatalf("boss pick error: %v", err)
				}
			}
		}

		// After 3rd kill, phase must be voting!
		stVote := decodeState(t, s, s.bossID)
		if stVote.Phase != PhaseVoting || stVote.SuccessfulKills != 3 {
			t.Fatalf("expected voting after 3rd kill, got phase=%s kills=%d", stVote.Phase, stVote.SuccessfulKills)
		}

		// Eliminated civilians MUST NOT be allowed to vote.
		deadCiv := eliminatedCivs[0]
		deadSt := decodeState(t, s, deadCiv)
		if deadSt.MyPrivate.CanVote {
			t.Fatalf("eliminated civilian should have canVote=false")
		}
		rawDeadVote, _ := json.Marshal(map[string]string{"targetId": s.bossID})
		if err := s.HandleAction(deadCiv, ActionVoteSubmit, rawDeadVote); err == nil {
			t.Fatalf("expected eliminated civilian vote to fail")
		}

		// Remaining alive players: 1 boss + 1 killer + 1 surviving civilian = 3 voters.
		aliveIDs := s.alivePlayerIDs()
		if len(aliveIDs) != 3 {
			t.Fatalf("expected 3 alive voters, got %d", len(aliveIDs))
		}
		aliveCiv := ""
		for _, id := range aliveIDs {
			if s.roles[id] == RoleCivilian {
				aliveCiv = id
			}
		}

		switch voteMode {
		case "catch_boss":
			// 2 votes on boss, 1 vote on aliveCiv -> Boss eliminated -> Good wins.
			for _, id := range aliveIDs {
				target := s.bossID
				if id == s.bossID {
					target = aliveCiv
				}
				raw, _ := json.Marshal(map[string]string{"targetId": target})
				if err := s.HandleAction(id, ActionVoteSubmit, raw); err != nil {
					t.Fatalf("vote error: %v", err)
				}
			}
		case "wrong_vote":
			// 2 votes on aliveCiv, 1 vote on boss -> Evil wins.
			for _, id := range aliveIDs {
				target := aliveCiv
				if id == aliveCiv {
					target = s.bossID
				}
				raw, _ := json.Marshal(map[string]string{"targetId": target})
				if err := s.HandleAction(id, ActionVoteSubmit, raw); err != nil {
					t.Fatalf("vote error: %v", err)
				}
			}
		case "tie":
			// 1 vote boss, 1 vote killer, 1 vote aliveCiv -> Tie -> Evil wins.
			targets := map[string]string{
				aliveIDs[0]: aliveIDs[1],
				aliveIDs[1]: aliveIDs[2],
				aliveIDs[2]: aliveIDs[0],
			}
			for _, id := range aliveIDs {
				raw, _ := json.Marshal(map[string]string{"targetId": targets[id]})
				if err := s.HandleAction(id, ActionVoteSubmit, raw); err != nil {
					t.Fatalf("vote error: %v", err)
				}
			}
		}

		finalSt := decodeState(t, s, s.bossID)
		if finalSt.Phase != PhaseGameOver || finalSt.Winner != wantWinner {
			t.Fatalf("voteMode=%s expected game_over winner=%s, got phase=%s winner=%s", voteMode, wantWinner, finalSt.Phase, finalSt.Winner)
		}
	}

	t.Run("CatchBossGoodWins", func(t *testing.T) { runFlow(t, "catch_boss", FactionGood) })
	t.Run("WrongVoteEvilWins", func(t *testing.T) { runFlow(t, "wrong_vote", FactionEvil) })
	t.Run("TieVoteEvilWins", func(t *testing.T) { runFlow(t, "tie", FactionEvil) })
}

func TestFriendlyFireBossImmediateGoodWin(t *testing.T) {
	eng := NewEngine()
	players := makeTestPlayers(5, 0)
	sessRaw, err := eng.NewSession("ROOM03", players, nil)
	if err != nil {
		t.Fatalf("NewSession error: %v", err)
	}
	s := sessRaw.(*Session)
	advanceBriefingClock(s, 6)
	_ = s.HandleAction("p1", ActionBriefingFinish, nil)

	raw, _ := json.Marshal(map[string]string{"targetId": s.bossID})
	if err := s.HandleAction(s.killerID, ActionMissionShoot, raw); err != nil {
		t.Fatalf("shoot boss error: %v", err)
	}
	st := decodeState(t, s, "p1")
	if st.Phase != PhaseGameOver || st.Winner != FactionGood || !st.FriendlyFireEnd {
		t.Fatalf("expected immediate Good win on friendly fire, got phase=%s winner=%s ff=%v", st.Phase, st.Winner, st.FriendlyFireEnd)
	}
}

func TestBulletsExhaustedBeforeThreeKillsGoodWins(t *testing.T) {
	eng := NewEngine()
	players := makeTestPlayers(5, 0)
	sessRaw, err := eng.NewSession("ROOM04", players, nil)
	if err != nil {
		t.Fatalf("NewSession error: %v", err)
	}
	s := sessRaw.(*Session)
	advanceBriefingClock(s, 6)
	_ = s.HandleAction("p1", ActionBriefingFinish, nil)

	// Miss all 4 shots -> after 4th bullet, Good wins immediately.
	for shot := 1; shot <= 4; shot++ {
		wrongCiv := ""
		for _, p := range players {
			if s.roles[p.ID] == RoleCivilian && p.ID != s.currentTargetID && s.alive[p.ID] {
				wrongCiv = p.ID
				break
			}
		}
		raw, _ := json.Marshal(map[string]string{"targetId": wrongCiv})
		if err := s.HandleAction(s.killerID, ActionMissionShoot, raw); err != nil {
			t.Fatalf("shot %d error: %v", shot, err)
		}
		if shot < 4 {
			if s.phase != PhaseBossPick {
				t.Fatalf("shot %d expected boss_pick, got %s", shot, s.phase)
			}
			rawPick, _ := json.Marshal(map[string]string{"targetId": s.currentTargetID})
			if err := s.HandleAction(s.bossID, ActionBossSelectTarget, rawPick); err != nil {
				t.Fatalf("boss pick error: %v", err)
			}
		}
	}

	st := decodeState(t, s, "p1")
	if st.Phase != PhaseGameOver || st.Winner != FactionGood || st.BulletsLeft != 0 {
		t.Fatalf("expected Good win after 4 bullets exhausted, got phase=%s winner=%s bullets=%d", st.Phase, st.Winner, st.BulletsLeft)
	}
}

func TestBotSimulationRunsToCompletion(t *testing.T) {
	eng := NewEngine()
	players := makeTestPlayers(6, 1)
	players[0].IsBot = true // all bots
	sessRaw, err := eng.NewSession("ROOM05", players, nil)
	if err != nil {
		t.Fatalf("NewSession error: %v", err)
	}
	s := sessRaw.(*Session)
	advanceBriefingClock(s, 6)

	for step := 0; step < 30; step++ {
		if s.phase == PhaseGameOver {
			break
		}
		if !s.StepBots() {
			break
		}
	}

	if s.phase != PhaseGameOver {
		t.Fatalf("expected bot simulation to reach game_over, stuck at phase=%s round=%d", s.phase, s.currentRound)
	}
}
