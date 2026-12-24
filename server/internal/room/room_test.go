package room

import (
	"encoding/json"
	"strings"
	"sync"
	"testing"
	"time"

	"velvetpass/server/internal/engine"
	"velvetpass/server/internal/engine/avalon"
	"velvetpass/server/internal/protocol"
)

type mockSink struct {
	mu       sync.Mutex
	messages []protocol.Envelope
	closed   bool
	notify   chan struct{}
}

func newMockSink() *mockSink {
	return &mockSink{notify: make(chan struct{}, 32)}
}

func (m *mockSink) Send(data []byte) bool {
	var env protocol.Envelope
	if err := json.Unmarshal(data, &env); err != nil {
		return false
	}
	m.mu.Lock()
	m.messages = append(m.messages, env)
	m.mu.Unlock()
	select {
	case m.notify <- struct{}{}:
	default:
	}
	return true
}

func (m *mockSink) Close() {
	m.mu.Lock()
	m.closed = true
	m.mu.Unlock()
}

func (m *mockSink) lastOfType(t string) (protocol.Envelope, bool) {
	m.mu.Lock()
	defer m.mu.Unlock()
	for i := len(m.messages) - 1; i >= 0; i-- {
		if m.messages[i].Type == t {
			return m.messages[i], true
		}
	}
	return protocol.Envelope{}, false
}

func (m *mockSink) waitForType(t string, timeout time.Duration) (protocol.Envelope, bool) {
	deadline := time.After(timeout)
	for {
		if env, ok := m.lastOfType(t); ok {
			return env, true
		}
		select {
		case <-m.notify:
		case <-deadline:
			return protocol.Envelope{}, false
		}
	}
}

func TestGenerateRoomCodeUnambiguous(t *testing.T) {
	for i := 0; i < 100; i++ {
		code, err := GenerateRoomCode()
		if err != nil {
			t.Fatalf("unexpected error: %v", err)
		}
		if len(code) != 6 {
			t.Fatalf("expected length 6, got %d (%s)", len(code), code)
		}
		for _, ch := range code {
			if ch < '0' || ch > '9' {
				t.Fatalf("room code contains non-digit char: %s", code)
			}
		}
	}
}

func TestRoomLifecycleAndAvalonStub(t *testing.T) {
	reg := engine.NewRegistry()
	reg.Register(avalon.NewEngine())
	mgr := NewManager(reg, 5*time.Minute)
	defer mgr.Shutdown()

	hub, err := mgr.CreateRoom(avalon.GameID, "p1")
	if err != nil {
		t.Fatalf("CreateRoom failed: %v", err)
	}

	s1 := newMockSink()
	s2 := newMockSink()

	if err := hub.Join("p1", "亚瑟", "crown", s1); err != nil {
		t.Fatalf("p1 join failed: %v", err)
	}
	if err := hub.Join("p2", "梅林", "owl", s2); err != nil {
		t.Fatalf("p2 join failed: %v", err)
	}

	// p2 readies up and host fills AI bots to 5 players.
	readyEnv, _ := protocol.NewEnvelope(protocol.TypePlayerReady, protocol.PlayerReadyPayload{Ready: true})
	hub.HandleMessage("p2", readyEnv)

	botAddEnv, _ := protocol.NewEnvelope(protocol.TypeBotAdd, protocol.BotAddPayload{Count: 0})
	hub.HandleMessage("p1", botAddEnv)

	// Host starts Avalon with 5 players (2 humans + 3 bots).
	startEnv, _ := protocol.NewEnvelope(protocol.TypeGameStart, protocol.GameStartPayload{})
	hub.HandleMessage("p1", startEnv)

	gameEnv, ok := s2.waitForType(protocol.TypeGameState, 2*time.Second)
	if !ok {
		t.Fatalf("expected game.state for p2")
	}
	if !strings.Contains(string(gameEnv.Payload), `"phase":"night"`) {
		t.Fatalf("unexpected game.state payload: %s", string(gameEnv.Payload))
	}

	// Return to lobby.
	returnEnv, _ := protocol.NewEnvelope(protocol.TypeGameReturnLobby, nil)
	hub.HandleMessage("p1", returnEnv)

	time.Sleep(80 * time.Millisecond)
	if got := hub.Summary().Status; got != StatusWaiting {
		t.Fatalf("expected status %s after returning to lobby, got %s", StatusWaiting, got)
	}

	// Host leaves -> p2 becomes host.
	hub.Leave("p1", s1)
	time.Sleep(80 * time.Millisecond)
	env, ok := s2.lastOfType(protocol.TypeRoomState)
	if !ok {
		t.Fatalf("expected room.state after host leave")
	}
	var rs protocol.RoomStatePayload
	if err := json.Unmarshal(env.Payload, &rs); err != nil {
		t.Fatalf("unmarshal room.state: %v", err)
	}
	if rs.HostID != "p2" {
		t.Fatalf("expected host transfer to p2, got %s", rs.HostID)
	}
}

func TestCreateRoomWithAvalonCustomConfig(t *testing.T) {
	reg := engine.NewRegistry()
	reg.Register(avalon.NewEngine())
	mgr := NewManager(reg, 5*time.Minute)
	defer mgr.Shutdown()

	customCfg := avalon.GameConfig{
		PlayerCount: 7,
		RoleCounts: map[avalon.RoleID]int{
			avalon.RoleMerlin:       1,
			avalon.RolePercival:     1,
			avalon.RoleLoyalServant: 2,
			avalon.RoleAssassin:     1,
			avalon.RoleMorgana:      1,
			avalon.RoleMordred:      1,
			avalon.RoleOberon:       0,
			avalon.RoleMinion:       0,
		},
		LadyOfLake: true,
	}
	rawCfg, _ := json.Marshal(customCfg)

	// Invalid mismatch should be rejected at room creation.
	if _, err := mgr.CreateRoomWithOptions(avalon.GameID, "p1", CreateRoomOptions{
		MaxPlayers: 6,
		GameConfig: rawCfg,
	}); err == nil {
		t.Fatalf("expected error when role count total (7) != maxPlayers (6)")
	}

	// Valid 7-player config should succeed and persist on room.
	hub, err := mgr.CreateRoomWithOptions(avalon.GameID, "p1", CreateRoomOptions{
		MaxPlayers: 7,
		GameConfig: rawCfg,
	})
	if err != nil {
		t.Fatalf("CreateRoomWithOptions failed: %v", err)
	}
	if hub.Summary().MaxPlayers != 7 {
		t.Fatalf("expected summary maxPlayers=7, got %d", hub.Summary().MaxPlayers)
	}

	s1 := newMockSink()
	if err := hub.Join("p1", "房主", "crown", s1); err != nil {
		t.Fatalf("p1 join failed: %v", err)
	}

	// Fill AI bots with Count=0 should fill up to configured maxPlayers (7).
	botAddEnv, _ := protocol.NewEnvelope(protocol.TypeBotAdd, protocol.BotAddPayload{Count: 0})
	hub.HandleMessage("p1", botAddEnv)
	time.Sleep(50 * time.Millisecond)

	env, ok := s1.lastOfType(protocol.TypeRoomState)
	if !ok {
		t.Fatalf("expected room.state")
	}
	var rs protocol.RoomStatePayload
	if err := json.Unmarshal(env.Payload, &rs); err != nil {
		t.Fatalf("unmarshal room.state: %v", err)
	}
	if rs.MaxPlayers != 7 || len(rs.Players) != 7 {
		t.Fatalf("expected 7/7 players, got %d/%d", len(rs.Players), rs.MaxPlayers)
	}
	if len(rs.GameConfig) == 0 {
		t.Fatalf("expected gameConfig in room.state")
	}

	// Starting game without explicit start config should use room's gameConfig.
	startEnv, _ := protocol.NewEnvelope(protocol.TypeGameStart, protocol.GameStartPayload{})
	hub.HandleMessage("p1", startEnv)
	gameEnv, ok := s1.waitForType(protocol.TypeGameState, 2*time.Second)
	if !ok {
		t.Fatalf("expected game.state after start")
	}
	if !strings.Contains(string(gameEnv.Payload), `"ladyOfLake":true`) {
		t.Fatalf("expected room gameConfig ladyOfLake=true in game.state: %s", string(gameEnv.Payload))
	}
}

type stubFinishableSession struct {
	mu       sync.Mutex
	round    int
	finished bool
	players  []protocol.PlayerInfo
}

func (s *stubFinishableSession) GameID() string { return "stub_rematch" }

func (s *stubFinishableSession) HandleAction(_ string, action string, _ json.RawMessage) error {
	s.mu.Lock()
	defer s.mu.Unlock()
	if action == "finish" {
		s.finished = true
	}
	return nil
}

func (s *stubFinishableSession) StateForPlayer(_ string) (json.RawMessage, error) {
	s.mu.Lock()
	defer s.mu.Unlock()
	phase := "playing"
	if s.finished {
		phase = "game_over"
	}
	return json.Marshal(map[string]any{
		"gameId":      "stub_rematch",
		"phase":       phase,
		"matchSeq":    s.round,
		"playerCount": len(s.players),
	})
}

func (s *stubFinishableSession) IsFinished() bool {
	s.mu.Lock()
	defer s.mu.Unlock()
	return s.finished
}

type stubFinishableEngine struct {
	mu    sync.Mutex
	count int
}

func (e *stubFinishableEngine) ID() string { return "stub_rematch" }

func (e *stubFinishableEngine) Meta() protocol.GameMeta {
	return protocol.GameMeta{
		ID:         "stub_rematch",
		Name:       "Stub Rematch",
		MinPlayers: 2,
		MaxPlayers: 6,
	}
}

func (e *stubFinishableEngine) NewSession(_ string, players []protocol.PlayerInfo, _ json.RawMessage) (engine.GameSession, error) {
	e.mu.Lock()
	e.count++
	seq := e.count
	e.mu.Unlock()
	copied := make([]protocol.PlayerInfo, len(players))
	copy(copied, players)
	return &stubFinishableSession{
		round:   seq,
		players: copied,
	}, nil
}

func TestRematchAfterGameOver(t *testing.T) {
	reg := engine.NewRegistry()
	reg.Register(&stubFinishableEngine{})
	mgr := NewManager(reg, 5*time.Minute)
	defer mgr.Shutdown()

	hub, err := mgr.CreateRoom("stub_rematch", "p1")
	if err != nil {
		t.Fatalf("CreateRoom failed: %v", err)
	}

	s1 := newMockSink()
	s2 := newMockSink()
	s3 := newMockSink()
	if err := hub.Join("p1", "房主", "crown", s1); err != nil {
		t.Fatalf("p1 join failed: %v", err)
	}
	if err := hub.Join("p2", "玩家2", "owl", s2); err != nil {
		t.Fatalf("p2 join failed: %v", err)
	}
	if err := hub.Join("p3", "玩家3", "moon", s3); err != nil {
		t.Fatalf("p3 join failed: %v", err)
	}

	readyEnv, _ := protocol.NewEnvelope(protocol.TypePlayerReady, protocol.PlayerReadyPayload{Ready: true})
	hub.HandleMessage("p2", readyEnv)
	hub.HandleMessage("p3", readyEnv)

	startEnv, _ := protocol.NewEnvelope(protocol.TypeGameStart, protocol.GameStartPayload{})
	hub.HandleMessage("p1", startEnv)

	gameEnv, ok := s1.waitForType(protocol.TypeGameState, 2*time.Second)
	if !ok || !strings.Contains(string(gameEnv.Payload), `"matchSeq":1`) {
		t.Fatalf("expected matchSeq=1 game.state, got ok=%v payload=%s", ok, string(gameEnv.Payload))
	}

	// While match is still active, TypeGameStart must be rejected.
	hub.HandleMessage("p1", startEnv)
	errEnv, ok := s1.waitForType(protocol.TypeError, 2*time.Second)
	if !ok || !strings.Contains(string(errEnv.Payload), `"invalid_state"`) {
		t.Fatalf("expected invalid_state error during active match, got ok=%v payload=%s", ok, string(errEnv.Payload))
	}

	// p3 disconnects during game, then match reaches game_over.
	hub.Leave("p3", s3)
	finishEnv, _ := protocol.NewEnvelope(protocol.TypeGameAction, protocol.GameActionPayload{Action: "finish"})
	hub.HandleMessage("p1", finishEnv)
	time.Sleep(80 * time.Millisecond)

	// Host triggers rematch directly via TypeGameStart.
	hub.HandleMessage("p1", startEnv)
	time.Sleep(80 * time.Millisecond)

	rematchEnv, ok := s1.lastOfType(protocol.TypeGameState)
	if !ok {
		t.Fatalf("expected game.state after rematch")
	}
	payload := string(rematchEnv.Payload)
	if !strings.Contains(payload, `"matchSeq":2`) || !strings.Contains(payload, `"phase":"playing"`) {
		t.Fatalf("expected new matchSeq=2 playing state after rematch, got: %s", payload)
	}
	if !strings.Contains(payload, `"playerCount":2`) {
		t.Fatalf("expected offline player p3 to be dropped on rematch (playerCount=2), got: %s", payload)
	}
}

func TestSecurityAndLifecycleFixes(t *testing.T) {
	reg := engine.NewRegistry()
	reg.Register(avalon.NewEngine())
	mgr := NewManager(reg, 20*time.Millisecond)
	defer mgr.Shutdown()

	// 1. Create an 8-player Avalon room (auto-populates 8-player gameConfig).
	hub, err := mgr.CreateRoomWithOptions(avalon.GameID, "p1", CreateRoomOptions{
		MaxPlayers: 8,
	})
	if err != nil {
		t.Fatalf("CreateRoomWithOptions failed: %v", err)
	}

	// 2. Token-protected join prevents impersonation by another client.
	s1 := newMockSink()
	s2 := newMockSink()
	if err := hub.JoinWithToken("p1", "房主", "crown", "secret-p1", s1); err != nil {
		t.Fatalf("p1 join failed: %v", err)
	}
	if err := hub.JoinWithToken("p1", "冒充者", "crown", "wrong-token", newMockSink()); err == nil {
		t.Fatalf("expected wrong token to be rejected on reconnect")
	}
	if err := hub.JoinWithToken("p2", "玩家2", "owl", "secret-p2", s2); err != nil {
		t.Fatalf("p2 join failed: %v", err)
	}

	// 3. Start Avalon with 5 seated players (2 humans + 3 bots) in an 8-player room.
	readyEnv, _ := protocol.NewEnvelope(protocol.TypePlayerReady, protocol.PlayerReadyPayload{Ready: true})
	hub.HandleMessage("p2", readyEnv)
	botAddEnv, _ := protocol.NewEnvelope(protocol.TypeBotAdd, protocol.BotAddPayload{Count: 3})
	hub.HandleMessage("p1", botAddEnv)
	startEnv, _ := protocol.NewEnvelope(protocol.TypeGameStart, protocol.GameStartPayload{})
	hub.HandleMessage("p1", startEnv)

	if _, ok := s2.waitForType(protocol.TypeGameState, 2*time.Second); !ok {
		t.Fatalf("expected avalon game.state to start cleanly with 5 players in 8-player room")
	}

	// 4. Kick mid-game must be rejected.
	kickEnv, _ := protocol.NewEnvelope(protocol.TypePlayerKick, protocol.PlayerKickPayload{TargetPlayerID: "p2"})
	hub.HandleMessage("p1", kickEnv)
	errEnv, ok := s1.waitForType(protocol.TypeError, 2*time.Second)
	if !ok || !strings.Contains(string(errEnv.Payload), `"invalid_state"`) {
		t.Fatalf("expected invalid_state on mid-game kick, got ok=%v payload=%s", ok, string(errEnv.Payload))
	}

	// 5. Original host disconnects mid-game -> p2 becomes host and can execute host-only night.finish.
	hub.Leave("p1", s1)
	time.Sleep(60 * time.Millisecond)

	finishNightEnv, _ := protocol.NewEnvelope(protocol.TypeGameAction, protocol.GameActionPayload{Action: "night.finish"})
	hub.HandleMessage("p2", finishNightEnv)
	time.Sleep(60 * time.Millisecond)

	gameEnv, ok := s2.lastOfType(protocol.TypeGameState)
	if !ok || !strings.Contains(string(gameEnv.Payload), `"phase":"team_proposal"`) {
		t.Fatalf("expected transferred host p2 to advance night.finish, got ok=%v payload=%s", ok, string(gameEnv.Payload))
	}

	// 6. All humans disconnect during StatusPlaying -> room becomes reapable after idleTTL.
	hub.Leave("p2", s2)
	time.Sleep(50 * time.Millisecond)
	if hub.OnlineHumanCount() != 0 {
		t.Fatalf("expected OnlineHumanCount=0, got %d", hub.OnlineHumanCount())
	}
	mgr.reapIdleRooms()
	if _, exists := mgr.GetRoom(hub.Code()); exists {
		t.Fatalf("expected abandoned StatusPlaying room to be reaped")
	}
}
