package avalon

import (
	"encoding/json"
	"testing"

	"velvetpass/server/internal/protocol"
)

func makeTestPlayers(n int) []protocol.PlayerInfo {
	players := make([]protocol.PlayerInfo, n)
	for i := 0; i < n; i++ {
		players[i] = protocol.PlayerInfo{
			ID:       string(rune('a' + i)),
			Nickname: "Player" + string(rune('A'+i)),
			AvatarID: "crown",
			Seat:     i + 1,
			IsHost:   i == 0,
			IsReady:  true,
			IsOnline: true,
		}
	}
	return players
}

func TestBoardRulesAndVisionIsolation(t *testing.T) {
	for n := 5; n <= 10; n++ {
		cfg := DefaultConfigForCount(n)
		deck, board, err := BuildRoleDeck(n, cfg)
		if err != nil {
			t.Fatalf("n=%d failed: %v", n, err)
		}
		if len(deck) != n {
			t.Fatalf("n=%d expected %d roles, got %d", n, n, len(deck))
		}
		good, evil := 0, 0
		for _, r := range deck {
			if GetRoleInfo(r).Faction == FactionGood {
				good++
			} else {
				evil++
			}
		}
		if good != board.GoodCount || evil != board.EvilCount {
			t.Fatalf("n=%d mismatch good/evil: got %d/%d, want %d/%d", n, good, evil, board.GoodCount, board.EvilCount)
		}
		if n >= 7 && board.Quests[3].FailsRequired != 2 {
			t.Fatalf("n=%d quest 4 should require 2 fails", n)
		}
	}

	// Verify strict vision rules with Mordred and Oberon present.
	roles := map[string]RoleID{
		"merlin":   RoleMerlin,
		"percival": RolePercival,
		"loyal":    RoleLoyalServant,
		"assassin": RoleAssassin,
		"morgana":  RoleMorgana,
		"mordred":  RoleMordred,
		"oberon":   RoleOberon,
	}

	// Merlin sees Assassin, Morgana, Oberon — NOT Mordred.
	merlinVision := ComputeVision("merlin", roles)
	if len(merlinVision) != 3 {
		t.Fatalf("expected Merlin to see 3 evils (excluding Mordred), got %d", len(merlinVision))
	}
	for _, h := range merlinVision {
		if h.PlayerID == "mordred" {
			t.Fatalf("Merlin must NOT see Mordred")
		}
	}

	// Percival sees Merlin and Morgana.
	percivalVision := ComputeVision("percival", roles)
	if len(percivalVision) != 2 {
		t.Fatalf("expected Percival to see 2 candidates, got %d", len(percivalVision))
	}

	// Assassin sees Morgana and Mordred — NOT Oberon.
	assassinVision := ComputeVision("assassin", roles)
	if len(assassinVision) != 2 {
		t.Fatalf("expected Assassin to see 2 teammates (excluding Oberon), got %d", len(assassinVision))
	}
	for _, h := range assassinVision {
		if h.PlayerID == "oberon" {
			t.Fatalf("Assassin must NOT see Oberon")
		}
	}

	// Oberon & Loyal Servant see nobody.
	if len(ComputeVision("oberon", roles)) != 0 {
		t.Fatalf("Oberon should see nobody")
	}
	if len(ComputeVision("loyal", roles)) != 0 {
		t.Fatalf("Loyal Servant should see nobody")
	}
}

func TestFullAvalonGameWithLadyAndAssassination(t *testing.T) {
	eng := NewEngine()
	players := makeTestPlayers(7)
	cfgJSON, _ := json.Marshal(GameConfig{
		IncludePercival: true,
		IncludeMorgana:  true,
		IncludeOberon:   true,
		LadyOfLake:      true,
	})
	rawSess, err := eng.NewSession("TEST01", players, cfgJSON)
	if err != nil {
		t.Fatalf("NewSession failed: %v", err)
	}
	sess := rawSess.(*Session)

	// Host finishes night.
	if err := sess.HandleAction("a", ActionNightFinish, nil); err != nil {
		t.Fatalf("night finish failed: %v", err)
	}
	if sess.phase != PhaseTeamProposal {
		t.Fatalf("expected team_proposal, got %s", sess.phase)
	}

	// Complete 3 successful quests using only Good players (so we trigger Lady of Lake after Q2 and Assassination after Q3).
	var goodIDs []string
	var assassinID, merlinID string
	for _, p := range players {
		r := sess.roles[p.ID]
		if GetRoleInfo(r).Faction == FactionGood {
			goodIDs = append(goodIDs, p.ID)
		}
		if r == RoleAssassin {
			assassinID = p.ID
		}
		if r == RoleMerlin {
			merlinID = p.ID
		}
	}

	for round := 1; round <= 3; round++ {
		leader := sess.currentLeader().ID
		teamSize := sess.currentQuest().TeamSize
		team := goodIDs[:teamSize]

		payload, _ := json.Marshal(map[string]any{"teamIds": team})
		if err := sess.HandleAction(leader, ActionTeamPropose, payload); err != nil {
			t.Fatalf("round %d propose failed: %v", round, err)
		}

		// Everyone approves.
		votePayload, _ := json.Marshal(map[string]any{"approve": true})
		for _, p := range players {
			if err := sess.HandleAction(p.ID, ActionTeamVote, votePayload); err != nil {
				t.Fatalf("round %d vote failed: %v", round, err)
			}
		}
		if sess.phase != PhaseVoteResult {
			t.Fatalf("round %d expected vote_result, got %s", round, sess.phase)
		}
		if err := sess.HandleAction("a", ActionVoteContinue, nil); err != nil {
			t.Fatalf("round %d vote continue failed: %v", round, err)
		}

		// Team executes quest with Success.
		questPayload, _ := json.Marshal(map[string]any{"success": true})
		for _, id := range team {
			if err := sess.HandleAction(id, ActionQuestSubmit, questPayload); err != nil {
				t.Fatalf("round %d quest submit failed: %v", round, err)
			}
		}
		if sess.phase != PhaseQuestResult {
			t.Fatalf("round %d expected quest_result, got %s", round, sess.phase)
		}
		if err := sess.HandleAction("a", ActionQuestContinue, nil); err != nil {
			t.Fatalf("round %d quest continue failed: %v", round, err)
		}

		// After round 2, Lady of the Lake should trigger!
		if round == 2 {
			if sess.phase != PhaseLadyOfLake {
				t.Fatalf("expected lady_of_lake after round 2, got %s", sess.phase)
			}
			holder := sess.ladyHolderID
			target := ""
			for _, p := range players {
				if !sess.ladyUsed[p.ID] {
					target = p.ID
					break
				}
			}
			inspectPayload, _ := json.Marshal(map[string]any{"targetId": target})
			if err := sess.HandleAction(holder, ActionLadyInspect, inspectPayload); err != nil {
				t.Fatalf("lady inspect failed: %v", err)
			}
			// Verify ONLY holder receives MyLadyResult.
			holderStateBytes, _ := sess.StateForPlayer(holder)
			var holderState PlayerScopedState
			_ = json.Unmarshal(holderStateBytes, &holderState)
			if holderState.MyLadyResult == nil || holderState.MyLadyResult.TargetID != target {
				t.Fatalf("holder should see private lady result")
			}
			otherStateBytes, _ := sess.StateForPlayer(target)
			var otherState PlayerScopedState
			_ = json.Unmarshal(otherStateBytes, &otherState)
			if otherState.MyLadyResult != nil {
				t.Fatalf("non-holder must NOT see private lady result")
			}

			if err := sess.HandleAction(holder, ActionLadyContinue, nil); err != nil {
				t.Fatalf("lady continue failed: %v", err)
			}
		}
	}

	// After 3 Good quest successes, should enter Assassination!
	if sess.phase != PhaseAssassination {
		t.Fatalf("expected assassination phase, got %s", sess.phase)
	}

	// Assassin hits Merlin -> Evil wins!
	assPayload, _ := json.Marshal(map[string]any{"targetId": merlinID})
	if err := sess.HandleAction(assassinID, ActionAssassinate, assPayload); err != nil {
		t.Fatalf("assassinate failed: %v", err)
	}
	if sess.phase != PhaseGameOver || sess.winner != FactionEvil {
		t.Fatalf("expected evil win by assassination, got phase=%s winner=%s", sess.phase, sess.winner)
	}
}
