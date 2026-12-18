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
		if strings.ContainsAny(code, "01OI") {
			t.Fatalf("room code contains ambiguous char: %s", code)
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
