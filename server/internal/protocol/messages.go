package protocol

import (
	"encoding/json"
	"time"
)

// Message types exchanged between iOS clients and the Go server.
const (
	TypeRoomState       = "room.state"
	TypeRoomClosed      = "room.closed"
	TypePlayerReady     = "player.ready"
	TypePlayerKick      = "player.kick"
	TypeBotAdd          = "bot.add"
	TypeBotRemove       = "bot.remove"
	TypeRoomConfig      = "room.config"
	TypeGameSelect      = "game.select"
	TypeGameStart       = "game.start"
	TypeGameReturnLobby = "game.return_lobby"
	TypeGameAction      = "game.action"
	TypeGameState       = "game.state"
	TypePing            = "ping"
	TypePong            = "pong"
	TypeError           = "error"
)

// Envelope is the uniform JSON frame for all WebSocket communication.
type Envelope struct {
	Type    string          `json:"type"`
	Payload json.RawMessage `json:"payload,omitempty"`
	Ts      int64           `json:"ts"`
}

func NewEnvelope(msgType string, payload any) (Envelope, error) {
	var raw json.RawMessage
	if payload != nil {
		b, err := json.Marshal(payload)
		if err != nil {
			return Envelope{}, err
		}
		raw = b
	}
	return Envelope{
		Type:    msgType,
		Payload: raw,
		Ts:      time.Now().UnixMilli(),
	}, nil
}

// PlayerInfo represents a player seated in a room.
type PlayerInfo struct {
	ID       string `json:"id"`
	Nickname string `json:"nickname"`
	AvatarID string `json:"avatarId"`
	Seat     int    `json:"seat"`
	IsHost   bool   `json:"isHost"`
	IsReady  bool   `json:"isReady"`
	IsOnline bool   `json:"isOnline"`
	IsBot    bool   `json:"isBot"`
}

// GameMeta describes a registered tabletop game plugin.
type GameMeta struct {
	ID             string `json:"id"`
	Name           string `json:"name"`
	EnglishName    string `json:"englishName"`
	Tagline        string `json:"tagline"`
	MinPlayers     int    `json:"minPlayers"`
	MaxPlayers     int    `json:"maxPlayers"`
	RecommendedMin int    `json:"recommendedMin"`
	RecommendedMax int    `json:"recommendedMax"`
	DurationText   string `json:"durationText"`
	Status         string `json:"status"` // "skeleton" | "playable" | "coming_soon"
}

// RoomStatePayload is broadcast to all room members whenever room state changes.
type RoomStatePayload struct {
	RoomCode   string          `json:"roomCode"`
	Status     string          `json:"status"` // "waiting" | "playing"
	HostID     string          `json:"hostId"`
	GameID     string          `json:"gameId"`
	GameMeta   GameMeta        `json:"gameMeta"`
	MaxPlayers int             `json:"maxPlayers"`
	GameConfig json.RawMessage `json:"gameConfig,omitempty"`
	Players    []PlayerInfo    `json:"players"`
	CreatedAt  int64           `json:"createdAt"`
}

// Inbound client payloads.
type PlayerReadyPayload struct {
	Ready bool `json:"ready"`
}

type PlayerKickPayload struct {
	TargetPlayerID string `json:"targetPlayerId"`
}

type BotAddPayload struct {
	Count int `json:"count"` // e.g., 1 to add one bot, or 0 to fill up to minPlayers
}

type BotRemovePayload struct {
	BotID string `json:"botId,omitempty"` // empty removes the last added bot
}

type GameSelectPayload struct {
	GameID string `json:"gameId"`
}

type RoomConfigPayload struct {
	MaxPlayers int             `json:"maxPlayers,omitempty"`
	GameConfig json.RawMessage `json:"gameConfig,omitempty"`
}

type GameStartPayload struct {
	// AllowPreviewMode permits starting the skeleton table with fewer than minPlayers for testing.
	AllowPreviewMode bool            `json:"allowPreviewMode,omitempty"`
	Config           json.RawMessage `json:"config,omitempty"`
}

type GameActionPayload struct {
	Action string          `json:"action"`
	Data   json.RawMessage `json:"data,omitempty"`
}

// Outbound error payload.
type ErrorPayload struct {
	Code    string `json:"code"`
	Message string `json:"message"`
}

// Outbound room closed payload.
type RoomClosedPayload struct {
	Reason string `json:"reason"`
}

// REST request/response models.
type CreateRoomRequest struct {
	GameID     string          `json:"gameId"`
	HostID     string          `json:"hostId"`
	Nickname   string          `json:"nickname"`
	AvatarID   string          `json:"avatarId"`
	MaxPlayers int             `json:"maxPlayers,omitempty"`
	GameConfig json.RawMessage `json:"gameConfig,omitempty"`
}

type CreateRoomResponse struct {
	RoomCode   string          `json:"roomCode"`
	GameID     string          `json:"gameId"`
	GameMeta   GameMeta        `json:"gameMeta"`
	MaxPlayers int             `json:"maxPlayers"`
	GameConfig json.RawMessage `json:"gameConfig,omitempty"`
}

type RoomSummaryResponse struct {
	RoomCode    string   `json:"roomCode"`
	Status      string   `json:"status"`
	GameID      string   `json:"gameId"`
	GameMeta    GameMeta `json:"gameMeta"`
	PlayerCount int      `json:"playerCount"`
	MaxPlayers  int      `json:"maxPlayers"`
}
