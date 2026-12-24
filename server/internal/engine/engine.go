package engine

import (
	"encoding/json"

	"velvetpass/server/internal/protocol"
)

// GameSession represents a single live game instance inside a room.
// StateForPlayer returns a player-scoped view so hidden roles (e.g., Avalon)
// are never leaked to unauthorized clients.
type GameSession interface {
	GameID() string
	HandleAction(playerID string, action string, data json.RawMessage) error
	StateForPlayer(playerID string) (json.RawMessage, error)
}

// BotAwareSession is an optional interface implemented by games that can
// drive AI bot players automatically after state transitions.
type BotAwareSession interface {
	StepBots() bool
}

// FinishAwareSession is an optional interface implemented by games that can
// report whether the current match has reached a terminal (game over) state.
type FinishAwareSession interface {
	IsFinished() bool
}

// HostAwareSession is an optional interface implemented by games that need
// to stay in sync when room host ownership transfers mid-game.
type HostAwareSession interface {
	SetHost(playerID string)
}

// VoiceCueSession is an optional interface implemented by games that emit
// server-driven voice narration cues, allowing the room hub to serve
// authorized TTS audio for active/recent cues without exposing an open proxy.
type VoiceCueSession interface {
	CurrentVoiceCue() (id int, lines []string)
}

// GameEngine is the plugin interface every tabletop game implements on the server.
type GameEngine interface {
	ID() string
	Meta() protocol.GameMeta
	NewSession(roomCode string, players []protocol.PlayerInfo, config json.RawMessage) (GameSession, error)
}

// ConfigValidator is an optional interface implemented by games that support
// validating and normalizing room-level game configuration at room creation or update time.
type ConfigValidator interface {
	ValidateConfig(playerCount int, config json.RawMessage) (json.RawMessage, error)
}
