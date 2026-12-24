package transport

import (
	"encoding/json"
	"log"
	"net/http"
	"sync"
	"time"

	"github.com/gorilla/websocket"

	"velvetpass/server/internal/protocol"
)

const (
	writeWait      = 10 * time.Second
	pongWait       = 45 * time.Second
	pingPeriod     = 20 * time.Second
	maxMessageSize = 64 * 1024
)

var upgrader = websocket.Upgrader{
	ReadBufferSize:  4096,
	WriteBufferSize: 4096,
	CheckOrigin: func(_ *http.Request) bool {
		return true
	},
}

type wsClient struct {
	conn        *websocket.Conn
	sendCh      chan []byte
	mu          sync.RWMutex
	closed      bool
	pumpStarted bool
}

func newWSClient(conn *websocket.Conn) *wsClient {
	return &wsClient{
		conn:   conn,
		sendCh: make(chan []byte, 64),
	}
}

func (c *wsClient) Send(data []byte) bool {
	c.mu.RLock()
	defer c.mu.RUnlock()
	if c.closed {
		return false
	}
	select {
	case c.sendCh <- data:
		return true
	default:
		return false
	}
}

func (c *wsClient) Close() {
	c.mu.Lock()
	if c.closed {
		c.mu.Unlock()
		return
	}
	c.closed = true
	close(c.sendCh)
	shouldCloseConn := !c.pumpStarted
	c.mu.Unlock()

	if shouldCloseConn {
		_ = c.conn.Close()
	}
}

func (c *wsClient) startWritePump() {
	c.mu.Lock()
	if c.closed {
		c.mu.Unlock()
		_ = c.conn.Close()
		return
	}
	c.pumpStarted = true
	c.mu.Unlock()
	go c.writePump()
}

func (s *Server) handleWebSocket(w http.ResponseWriter, r *http.Request) {
	q := r.URL.Query()
	roomCode := q.Get("room")
	playerID := q.Get("playerId")
	nickname := q.Get("name")
	avatarID := q.Get("avatar")
	token := q.Get("token")

	if roomCode == "" || playerID == "" {
		writeJSONError(w, http.StatusBadRequest, "missing room or playerId query parameter")
		return
	}

	hub, ok := s.manager.GetRoom(roomCode)
	if !ok {
		writeJSONError(w, http.StatusNotFound, "房间不存在或已解散")
		return
	}

	conn, err := upgrader.Upgrade(w, r, nil)
	if err != nil {
		log.Printf("[ws] upgrade failed: %v", err)
		return
	}

	client := newWSClient(conn)
	if err := hub.JoinWithToken(playerID, nickname, avatarID, token, client); err != nil {
		env, _ := protocol.NewEnvelope(protocol.TypeError, protocol.ErrorPayload{
			Code:    "join_failed",
			Message: err.Error(),
		})
		if b, marshalErr := json.Marshal(env); marshalErr == nil {
			_ = conn.SetWriteDeadline(time.Now().Add(writeWait))
			_ = conn.WriteMessage(websocket.TextMessage, b)
		}
		client.Close()
		return
	}

	client.startWritePump()

	// Read pump runs on the current goroutine.
	defer func() {
		hub.Leave(playerID, client)
		client.Close()
	}()

	conn.SetReadLimit(maxMessageSize)
	_ = conn.SetReadDeadline(time.Now().Add(pongWait))
	conn.SetPongHandler(func(string) error {
		return conn.SetReadDeadline(time.Now().Add(pongWait))
	})

	for {
		_, data, err := conn.ReadMessage()
		if err != nil {
			break
		}
		_ = conn.SetReadDeadline(time.Now().Add(pongWait))

		var env protocol.Envelope
		if err := json.Unmarshal(data, &env); err != nil {
			continue
		}
		hub.HandleMessage(playerID, env)
	}
}

func (c *wsClient) writePump() {
	ticker := time.NewTicker(pingPeriod)
	defer func() {
		ticker.Stop()
		c.Close()
		_ = c.conn.Close()
	}()

	for {
		select {
		case msg, ok := <-c.sendCh:
			_ = c.conn.SetWriteDeadline(time.Now().Add(writeWait))
			if !ok {
				_ = c.conn.WriteMessage(websocket.CloseMessage, []byte{})
				return
			}
			if err := c.conn.WriteMessage(websocket.TextMessage, msg); err != nil {
				return
			}

		case <-ticker.C:
			_ = c.conn.SetWriteDeadline(time.Now().Add(writeWait))
			if err := c.conn.WriteMessage(websocket.PingMessage, nil); err != nil {
				return
			}
		}
	}
}
