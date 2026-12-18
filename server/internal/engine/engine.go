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

// GameEngine is the plugin interface every tabletop game implements on the server.
type GameEngine interface {
	ID() string
	Meta() protocol.GameMeta
	NewSession(roomCode string, players []protocol.PlayerInfo, config json.RawMessage) (GameSession, error)
}
