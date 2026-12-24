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

func advanceClock(s *Session, seconds int) {
	base := time.UnixMilli(s.nowMs())
	s.nowFunc = func() time.Time {
		return base.Add(time.Duration(seconds) * time.Second)
	}
}

func advanceBriefingClock(s *Session, seconds int) {
	base := time.UnixMilli(s.phaseStartedAt)
	s.nowFunc = func() time.Time {
		return base.Add(time.Duration(seconds) * time.Second)
	}
}

func TestConfigValidation(t *testing.T) {
	eng := NewEngine()

	// 4 players -> invalid (need at least 5 players)
	if _, err := eng.ValidateConfig(4, nil); err == nil {
		t.Fatalf("expected 4p invalid")
	}
	// 5 players -> valid, normalized to 1 killer, 3 bullets, 2 target kills
	raw5, err := eng.ValidateConfig(5, json.RawMessage(`{"playerCount":5,"killerCount":2}`))
	if err != nil {
		t.Fatalf("expected 5p valid, got %v", err)
	}
	var cfg5 GameConfig
	if err := json.Unmarshal(raw5, &cfg5); err != nil {
		t.Fatalf("unmarshal normalized 5p config error: %v", err)
	}
	if cfg5.PlayerCount != 5 || cfg5.KillerCount != 1 || cfg5.TotalBullets != 3 || cfg5.TargetKills != 2 {
		t.Fatalf("unexpected normalized 5p config: %+v", cfg5)
	}
	// 6 players -> valid, normalized to 1 killer, 4 bullets, 3 target kills
	raw6, err := eng.ValidateConfig(6, json.RawMessage(`{"playerCount":6,"killerCount":2}`))
	if err != nil {
		t.Fatalf("expected 6p valid, got %v", err)
	}
	var cfg6 GameConfig
	if err := json.Unmarshal(raw6, &cfg6); err != nil {
		t.Fatalf("unmarshal normalized 6p config error: %v", err)
	}
	if cfg6.PlayerCount != 6 || cfg6.KillerCount != 1 || cfg6.TotalBullets != 4 || cfg6.TargetKills != 3 {
		t.Fatalf("unexpected normalized 6p config: %+v", cfg6)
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
	// - Civilian sees neither secretSignal, currentTargetId, nor selectableTargetIds
	// - Killer sees secretSignal, NEVER currentTargetId or selectableTargetIds
	// - Boss sees secretSignal, currentTargetId (civilian), and selectableTargetIds (only alive civilians)
	civState := decodeState(t, s, civID)
	if civState.MyPrivate.SecretSignal != nil || civState.MyPrivate.CurrentTargetID != "" || len(civState.MyPrivate.SelectableTargetIDs) > 0 {
		t.Fatalf("civilian leaked secret info: %+v", civState.MyPrivate)
	}
	killerState := decodeState(t, s, killerID)
	if killerState.MyPrivate.SecretSignal == nil {
		t.Fatalf("killer must see secretSignal")
	}
	if killerState.MyPrivate.CurrentTargetID != "" || len(killerState.MyPrivate.SelectableTargetIDs) > 0 {
		t.Fatalf("killer must not see boss currentTargetId or selectableTargetIds")
	}
	bossState := decodeState(t, s, bossID)
	if bossState.MyPrivate.SecretSignal == nil || bossState.MyPrivate.SecretSignal.ID != killerState.MyPrivate.SecretSignal.ID {
		t.Fatalf("boss and killer must share the same secretSignal")
	}
	if bossState.MyPrivate.CurrentTargetID == "" || s.roles[bossState.MyPrivate.CurrentTargetID] != RoleCivilian {
		t.Fatalf("boss initial target must be a civilian, got %q", bossState.MyPrivate.CurrentTargetID)
	}
	if len(bossState.MyPrivate.SelectableTargetIDs) != 3 {
		t.Fatalf("5p boss must see 3 selectable civilians, got %v", bossState.MyPrivate.SelectableTargetIDs)
	}
	for _, id := range bossState.MyPrivate.SelectableTargetIDs {
		if id == bossID || id == killerID {
			t.Fatalf("selectableTargetIds must not include boss or killer: %v", bossState.MyPrivate.SelectableTargetIDs)
		}
	}

	// Mandatory 5-second lock: confirming at t=2s must fail.
	advanceBriefingClock(s, 2)
	if err := s.HandleAction("p1", ActionBriefingConfirm, nil); err == nil {
		t.Fatalf("expected briefing.confirm before 5s to fail")
	}
	if err := s.HandleAction("p1", ActionBriefingFinish, nil); err == nil {
		t.Fatalf("expected briefing.finish before 5s to fail")
	}

	// After 5 seconds, all players can confirm and transition to mission (5p: 3 bullets, 2 target kills).
	advanceBriefingClock(s, 5)
	for _, p := range players {
		if err := s.HandleAction(p.ID, ActionBriefingConfirm, nil); err != nil {
			t.Fatalf("confirm failed for %s: %v", p.ID, err)
		}
	}
	st := decodeState(t, s, bossID)
	if st.Phase != PhaseMission || st.BulletsLeft != 3 || st.TargetKills != 2 || st.SuccessfulKills != 0 {
		t.Fatalf("expected 5p mission phase with 3 bullets, 2 target kills and 0 kills, got phase=%s bullets=%d target=%d kills=%d", st.Phase, st.BulletsLeft, st.TargetKills, st.SuccessfulKills)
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
		wantMissLead := fmt.Sprintf("%s，走你！", s.playerLabel(wrongCiv))
		if len(st.VoiceCue.Sequence) == 0 || st.VoiceCue.Sequence[0] != wantMissLead {
			t.Fatalf("expected miss voice lead %q, got %#v", wantMissLead, st.VoiceCue.Sequence)
		}
		if !s.alive[wrongCiv] {
			t.Fatalf("wrongly shot civilian must remain alive")
		}

		// Boss cannot pick the killer as target.
		rawPickKiller, _ := json.Marshal(map[string]string{"targetId": s.killerID})
		if err := s.HandleAction(s.bossID, ActionBossSelectTarget, rawPickKiller); err == nil {
			t.Fatalf("expected boss selecting killer as target to fail")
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

		// Shooting during wake-up delay must be rejected.
		rawEarly, _ := json.Marshal(map[string]string{"targetId": origTarget})
		if err := s.HandleAction(s.killerID, ActionMissionShoot, rawEarly); err == nil {
			t.Fatalf("expected shooting before wakeUpAt to fail")
		}
		advanceClock(s, 3)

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
				advanceClock(s, 3)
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

		// Self-vote must be rejected.
		rawSelfVote, _ := json.Marshal(map[string]string{"targetId": aliveCiv})
		if err := s.HandleAction(aliveCiv, ActionVoteSubmit, rawSelfVote); err == nil {
			t.Fatalf("expected self-vote to fail")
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

func TestFivePlayerTwoKillsAndHostForceFinishVote(t *testing.T) {
	eng := NewEngine()
	players := makeTestPlayers(5, 0) // 1 boss + 1 killer + 3 civilians -> 3 bullets, 2 target kills
	sessRaw, err := eng.NewSession("ROOM5P", players, nil)
	if err != nil {
		t.Fatalf("NewSession error: %v", err)
	}
	s := sessRaw.(*Session)
	advanceBriefingClock(s, 6)
	if err := s.HandleAction("p1", ActionBriefingFinish, nil); err != nil {
		t.Fatalf("briefing.finish error: %v", err)
	}

	// Land 2 hits -> must enter voting with 1 civilian still alive (3 alive voters total).
	for hitIdx := 1; hitIdx <= 2; hitIdx++ {
		rawHit, _ := json.Marshal(map[string]string{"targetId": s.currentTargetID})
		if err := s.HandleAction(s.killerID, ActionMissionShoot, rawHit); err != nil {
			t.Fatalf("hit %d error: %v", hitIdx, err)
		}
		if hitIdx == 1 {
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
			advanceClock(s, 3)
		}
	}

	if s.phase != PhaseVoting || len(s.alivePlayerIDs()) != 3 {
		t.Fatalf("5p after 2 kills expected voting with 3 alive players, got phase=%s alive=%d", s.phase, len(s.alivePlayerIDs()))
	}

	// Only 1 alive civilian votes for Boss; remaining 2 alive players don't vote.
	aliveCiv := ""
	for _, id := range s.alivePlayerIDs() {
		if s.roles[id] == RoleCivilian {
			aliveCiv = id
		}
	}
	rawVote, _ := json.Marshal(map[string]string{"targetId": s.bossID})
	if err := s.HandleAction(aliveCiv, ActionVoteSubmit, rawVote); err != nil {
		t.Fatalf("alive civ vote error: %v", err)
	}

	// Non-host cannot force finish vote.
	if err := s.HandleAction("p2", ActionVoteForceFinish, nil); err == nil {
		t.Fatalf("expected non-host vote.force_finish to fail")
	}

	// Host force finishes vote -> non-voters abstain, Boss gets 1 vote -> Good wins!
	if err := s.HandleAction("p1", ActionVoteForceFinish, nil); err != nil {
		t.Fatalf("host vote.force_finish error: %v", err)
	}
	st := decodeState(t, s, "p1")
	if st.Phase != PhaseGameOver || st.Winner != FactionGood || st.VoteOutcome == nil || st.VoteOutcome.AbstainCount != 2 {
		t.Fatalf("expected Good win with 2 abstains after force finish, got phase=%s winner=%s outcome=%+v", st.Phase, st.Winner, st.VoteOutcome)
	}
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
	wantBossLead := fmt.Sprintf("%s，走你！", s.playerLabel(s.bossID))
	if len(st.VoiceCue.Sequence) == 0 || st.VoiceCue.Sequence[0] != wantBossLead {
		t.Fatalf("expected friendly-fire voice lead %q, got %#v", wantBossLead, st.VoiceCue.Sequence)
	}
}

func TestBulletsImpossibleToReachTargetEndsEarlyGoodWins(t *testing.T) {
	eng := NewEngine()
	players := makeTestPlayers(6, 0) // 4 bullets, 3 target kills
	sessRaw, err := eng.NewSession("ROOM04", players, nil)
	if err != nil {
		t.Fatalf("NewSession error: %v", err)
	}
	s := sessRaw.(*Session)
	advanceBriefingClock(s, 6)
	_ = s.HandleAction("p1", ActionBriefingFinish, nil)

	// Miss shot 1 (3 bullets left, 0 kills -> 0+3 >= 3, continues).
	wrongCiv := ""
	for _, p := range players {
		if s.roles[p.ID] == RoleCivilian && p.ID != s.currentTargetID && s.alive[p.ID] {
			wrongCiv = p.ID
			break
		}
	}
	raw, _ := json.Marshal(map[string]string{"targetId": wrongCiv})
	if err := s.HandleAction(s.killerID, ActionMissionShoot, raw); err != nil {
		t.Fatalf("shot 1 error: %v", err)
	}
	if s.phase != PhaseBossPick {
		t.Fatalf("shot 1 expected boss_pick, got %s", s.phase)
	}
	rawPick, _ := json.Marshal(map[string]string{"targetId": s.currentTargetID})
	if err := s.HandleAction(s.bossID, ActionBossSelectTarget, rawPick); err != nil {
		t.Fatalf("boss pick error: %v", err)
	}
	advanceClock(s, 3)

	// Miss shot 2 (2 bullets left, 0 kills -> 0+2 < 3 -> Good wins immediately!).
	if err := s.HandleAction(s.killerID, ActionMissionShoot, raw); err != nil {
		t.Fatalf("shot 2 error: %v", err)
	}

	st := decodeState(t, s, "p1")
	if st.Phase != PhaseGameOver || st.Winner != FactionGood || st.BulletsLeft != 2 {
		t.Fatalf("expected immediate Good win when kills+bullets < targetKills, got phase=%s winner=%s bullets=%d", st.Phase, st.Winner, st.BulletsLeft)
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
		advanceClock(s, 3)
		if !s.StepBots() {
			break
		}
	}

	if s.phase != PhaseGameOver {
		t.Fatalf("expected bot simulation to reach game_over, stuck at phase=%s round=%d", s.phase, s.currentRound)
	}
}

func TestDebugRoleAssignmentOnlyWithBots(t *testing.T) {
	eng := NewEngine()

	// With bots: explicit debugBossId and debugKillerId must take effect.
	botPlayers := makeTestPlayers(6, 2) // p1..p2 humans, p3..p6 bots
	rawCfg, _ := json.Marshal(GameConfig{
		PlayerCount:   6,
		DebugBossID:   "p1",
		DebugKillerID: "p2",
	})
	sessRaw, err := eng.NewSession("ROOMDBG1", botPlayers, rawCfg)
	if err != nil {
		t.Fatalf("NewSession with bots error: %v", err)
	}
	s := sessRaw.(*Session)
	if s.bossID != "p1" || s.killerID != "p2" {
		t.Fatalf("expected boss=p1 killer=p2 with bots, got boss=%s killer=%s", s.bossID, s.killerID)
	}
	if s.roles[s.currentTargetID] != RoleCivilian {
		t.Fatalf("initial target must still be a civilian, got %s", s.roles[s.currentTargetID])
	}

	// Partial override: only debugKillerId specified.
	rawPartial, _ := json.Marshal(GameConfig{
		PlayerCount:   6,
		DebugKillerID: "p1",
	})
	sessPartial, err := eng.NewSession("ROOMDBG2", botPlayers, rawPartial)
	if err != nil {
		t.Fatalf("NewSession partial override error: %v", err)
	}
	sp := sessPartial.(*Session)
	if sp.killerID != "p1" || sp.bossID == "" || sp.bossID == "p1" {
		t.Fatalf("expected killer=p1 and distinct boss, got boss=%s killer=%s", sp.bossID, sp.killerID)
	}

	// Without bots (all humans): debug overrides must be ignored and stripped from config.
	humanPlayers := makeTestPlayers(6, 0)
	sessHuman, err := eng.NewSession("ROOMDBG3", humanPlayers, rawCfg)
	if err != nil {
		t.Fatalf("NewSession all-human error: %v", err)
	}
	sh := sessHuman.(*Session)
	if sh.config.DebugBossID != "" || sh.config.DebugKillerID != "" {
		t.Fatalf("expected debug overrides stripped in all-human room, got %+v", sh.config)
	}
}
