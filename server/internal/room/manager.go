package room

import (
	"crypto/rand"
	"encoding/json"
	"fmt"
	"math/big"
	"strings"
	"sync"
	"time"

	"velvetpass/server/internal/engine"
)

// 6-digit numeric room code for fast verbal sharing and numeric keypad entry.
const codeAlphabet = "0123456789"
const roomCodeLength = 6
const maxActiveRooms = 2000

type Manager struct {
	mu            sync.RWMutex
	rooms         map[string]*Hub
	registry      *engine.Registry
	idleTTL       time.Duration
	stopCh        chan struct{}
	onNewVoiceCue func([]string)
}

func (m *Manager) SetVoiceCueListener(fn func([]string)) {
	m.mu.Lock()
	m.onNewVoiceCue = fn
	m.mu.Unlock()
}

func NewManager(registry *engine.Registry, idleTTL time.Duration) *Manager {
	if idleTTL <= 0 {
		idleTTL = 10 * time.Minute
	}
	m := &Manager{
		rooms:    make(map[string]*Hub),
		registry: registry,
		idleTTL:  idleTTL,
		stopCh:   make(chan struct{}),
	}
	go m.reapLoop()
	return m
}

type CreateRoomOptions struct {
	MaxPlayers int
	GameConfig json.RawMessage
}

func (m *Manager) CreateRoom(gameID, hostID string) (*Hub, error) {
	return m.CreateRoomWithOptions(gameID, hostID, CreateRoomOptions{})
}

func (m *Manager) CreateRoomWithOptions(gameID, hostID string, opts CreateRoomOptions) (*Hub, error) {
	var eng engine.GameEngine
	var ok bool
	if gameID == "" {
		var err error
		eng, err = m.registry.Default()
		if err != nil {
			return nil, err
		}
	} else {
		eng, ok = m.registry.Get(gameID)
		if !ok {
			return nil, fmt.Errorf("unknown gameId: %s", gameID)
		}
	}

	meta := eng.Meta()
	maxPlayers := meta.MaxPlayers
	customMax := false
	if opts.MaxPlayers > 0 {
		if opts.MaxPlayers < meta.MinPlayers || opts.MaxPlayers > meta.MaxPlayers {
			return nil, fmt.Errorf("%s 房间人数需在 %d–%d 人之间", meta.Name, meta.MinPlayers, meta.MaxPlayers)
		}
		maxPlayers = opts.MaxPlayers
		customMax = true
	}

	var normalizedCfg json.RawMessage
	if len(opts.GameConfig) > 0 && string(opts.GameConfig) != "null" {
		if validator, ok := eng.(engine.ConfigValidator); ok {
			validated, err := validator.ValidateConfig(maxPlayers, opts.GameConfig)
			if err != nil {
				return nil, err
			}
			normalizedCfg = validated
		} else {
			normalizedCfg = opts.GameConfig
		}
	} else if customMax {
		if validator, ok := eng.(engine.ConfigValidator); ok {
			if validated, err := validator.ValidateConfig(maxPlayers, nil); err == nil {
				normalizedCfg = validated
			}
		}
	}

	m.mu.Lock()
	defer m.mu.Unlock()

	if len(m.rooms) >= maxActiveRooms {
		return nil, fmt.Errorf("当前活跃房间数已达上限，请稍后再试")
	}

	code, err := m.generateUniqueCodeLocked()
	if err != nil {
		return nil, err
	}
	hub := NewHubWithOptions(code, eng, m.registry, hostID, HubOptions{
		MaxPlayers:       maxPlayers,
		CustomMaxPlayers: customMax,
		GameConfig:       normalizedCfg,
		OnNewVoiceCue:    m.onNewVoiceCue,
	})
	m.rooms[code] = hub
	return hub, nil
}

func (m *Manager) GetRoom(code string) (*Hub, bool) {
	normalized := NormalizeCode(code)
	m.mu.RLock()
	defer m.mu.RUnlock()
	hub, ok := m.rooms[normalized]
	return hub, ok
}

func (m *Manager) ActiveRoomCount() int {
	m.mu.RLock()
	defer m.mu.RUnlock()
	return len(m.rooms)
}

func (m *Manager) Shutdown() {
	close(m.stopCh)
	m.mu.Lock()
	hubs := make([]*Hub, 0, len(m.rooms))
	for _, h := range m.rooms {
		hubs = append(hubs, h)
	}
	m.rooms = make(map[string]*Hub)
	m.mu.Unlock()

	for _, h := range hubs {
		h.Stop("server_shutdown")
	}
}

func (m *Manager) reapLoop() {
	ticker := time.NewTicker(1 * time.Minute)
	defer ticker.Stop()
	for {
		select {
		case <-ticker.C:
			m.reapIdleRooms()
		case <-m.stopCh:
			return
		}
	}
}

func (m *Manager) reapIdleRooms() {
	now := time.Now()
	var expired []*Hub

	m.mu.Lock()
	for code, hub := range m.rooms {
		if hub.OnlineHumanCount() == 0 && now.Sub(hub.LastActive()) > m.idleTTL {
			delete(m.rooms, code)
			expired = append(expired, hub)
		}
	}
	m.mu.Unlock()

	for _, hub := range expired {
		hub.Stop("idle_timeout")
	}
}

func (m *Manager) generateUniqueCodeLocked() (string, error) {
	for attempt := 0; attempt < 32; attempt++ {
		code, err := GenerateRoomCode()
		if err != nil {
			return "", err
		}
		if _, exists := m.rooms[code]; !exists {
			return code, nil
		}
	}
	return "", fmt.Errorf("failed to allocate unique room code")
}

func GenerateRoomCode() (string, error) {
	max := big.NewInt(int64(len(codeAlphabet)))
	var b strings.Builder
	b.Grow(roomCodeLength)
	for i := 0; i < roomCodeLength; i++ {
		n, err := rand.Int(rand.Reader, max)
		if err != nil {
			return "", err
		}
		b.WriteByte(codeAlphabet[n.Int64()])
	}
	return b.String(), nil
}

func NormalizeCode(code string) string {
	return strings.ToUpper(strings.TrimSpace(code))
}
