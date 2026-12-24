package transport

import (
	"encoding/json"
	"errors"
	"log"
	"net/http"
	"strconv"
	"strings"
	"time"

	"velvetpass/server/internal/engine"
	"velvetpass/server/internal/protocol"
	"velvetpass/server/internal/room"
	"velvetpass/server/internal/tts"
	"velvetpass/server/internal/version"
)

type Server struct {
	manager  *room.Manager
	registry *engine.Registry
	tts      *tts.Service
	mux      *http.ServeMux
	started  time.Time
}

func NewServer(manager *room.Manager, registry *engine.Registry) *Server {
	s := &Server{
		manager:  manager,
		registry: registry,
		mux:      http.NewServeMux(),
		started:  time.Now(),
	}
	s.routes()
	return s
}

func (s *Server) SetTTS(svc *tts.Service) {
	s.tts = svc
}

func (s *Server) Handler() http.Handler {
	return withCORS(s.mux)
}

func (s *Server) routes() {
	s.mux.HandleFunc("/health", s.handleHealth)
	s.mux.HandleFunc("/api/v1/games", s.handleListGames)
	s.mux.HandleFunc("/api/v1/rooms", s.handleCreateRoom)
	s.mux.HandleFunc("/api/v1/rooms/", s.handleGetRoom)
	s.mux.HandleFunc("/ws", s.handleWebSocket)
}

func (s *Server) handleHealth(w http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodGet {
		writeJSONError(w, http.StatusMethodNotAllowed, "method not allowed")
		return
	}
	ttsEnabled := s.tts != nil && s.tts.Enabled()
	ttsModel := ""
	ttsVoice := ""
	if s.tts != nil {
		ttsModel = s.tts.Model()
		ttsVoice = s.tts.VoiceID()
	}
	writeJSON(w, http.StatusOK, map[string]any{
		"status":      "ok",
		"service":     "velvetpass-server",
		"version":     version.Version,
		"gitCommit":   version.GitCommit,
		"buildTime":   version.BuildTime,
		"activeRooms": s.manager.ActiveRoomCount(),
		"uptimeSec":   int64(time.Since(s.started).Seconds()),
		"games":       s.registry.ListMeta(),
		"ttsEnabled":  ttsEnabled,
		"ttsModel":    ttsModel,
		"ttsVoice":    ttsVoice,
	})
}

func (s *Server) handleListGames(w http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodGet {
		writeJSONError(w, http.StatusMethodNotAllowed, "method not allowed")
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{
		"games": s.registry.ListMeta(),
	})
}

func (s *Server) handleCreateRoom(w http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodPost {
		writeJSONError(w, http.StatusMethodNotAllowed, "method not allowed")
		return
	}
	r.Body = http.MaxBytesReader(w, r.Body, 64*1024)
	var req protocol.CreateRoomRequest
	if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
		writeJSONError(w, http.StatusBadRequest, "invalid request body")
		return
	}
	hub, err := s.manager.CreateRoomWithOptions(req.GameID, req.HostID, room.CreateRoomOptions{
		MaxPlayers: req.MaxPlayers,
		GameConfig: req.GameConfig,
	})
	if err != nil {
		writeJSONError(w, http.StatusBadRequest, err.Error())
		return
	}
	summary := hub.Summary()
	writeJSON(w, http.StatusCreated, protocol.CreateRoomResponse{
		RoomCode:   summary.RoomCode,
		GameID:     summary.GameID,
		GameMeta:   summary.GameMeta,
		MaxPlayers: summary.MaxPlayers,
		GameConfig: hub.GameConfig(),
	})
}

func (s *Server) handleGetRoom(w http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodGet {
		writeJSONError(w, http.StatusMethodNotAllowed, "method not allowed")
		return
	}
	rest := strings.TrimPrefix(r.URL.Path, "/api/v1/rooms/")
	rest = strings.Trim(rest, "/")
	if rest == "" {
		writeJSONError(w, http.StatusBadRequest, "missing room code")
		return
	}
	parts := strings.Split(rest, "/")
	code := parts[0]
	if len(parts) == 2 && parts[1] == "tts" {
		s.handleRoomTTS(w, r, code)
		return
	}
	if len(parts) != 1 {
		writeJSONError(w, http.StatusNotFound, "not found")
		return
	}
	hub, ok := s.manager.GetRoom(code)
	if !ok {
		writeJSONError(w, http.StatusNotFound, "房间不存在或已解散")
		return
	}
	writeJSON(w, http.StatusOK, hub.Summary())
}

func (s *Server) handleRoomTTS(w http.ResponseWriter, r *http.Request, code string) {
	if s.tts == nil || !s.tts.Enabled() {
		writeJSONError(w, http.StatusServiceUnavailable, "tts not configured")
		return
	}
	hub, ok := s.manager.GetRoom(code)
	if !ok {
		writeJSONError(w, http.StatusNotFound, "房间不存在或已解散")
		return
	}
	cueID, err := strconv.Atoi(r.URL.Query().Get("cue"))
	if err != nil || cueID <= 0 {
		writeJSONError(w, http.StatusBadRequest, "invalid cue parameter")
		return
	}
	lineIdx := 0
	if rawLine := r.URL.Query().Get("line"); rawLine != "" {
		parsedLine, err := strconv.Atoi(rawLine)
		if err != nil || parsedLine < 0 {
			writeJSONError(w, http.StatusBadRequest, "invalid line parameter")
			return
		}
		lineIdx = parsedLine
	}
	line, ok := hub.VoiceCueLine(cueID, lineIdx)
	if !ok {
		writeJSONError(w, http.StatusNotFound, "voice cue line not found")
		return
	}

	audio, err := s.tts.Synthesize(r.Context(), line)
	if err != nil {
		if errors.Is(err, tts.ErrDisabled) {
			writeJSONError(w, http.StatusServiceUnavailable, "tts not configured")
			return
		}
		log.Printf("[tts] synthesize error (room=%s cue=%d line=%d): %v", code, cueID, lineIdx, err)
		writeJSONError(w, http.StatusBadGateway, "tts synthesis failed")
		return
	}

	w.Header().Set("Content-Type", "audio/mpeg")
	w.Header().Set("Content-Length", strconv.Itoa(len(audio)))
	w.Header().Set("Cache-Control", "public, max-age=86400")
	w.WriteHeader(http.StatusOK)
	_, _ = w.Write(audio)
}

func writeJSON(w http.ResponseWriter, status int, v any) {
	w.Header().Set("Content-Type", "application/json; charset=utf-8")
	w.WriteHeader(status)
	_ = json.NewEncoder(w).Encode(v)
}

func writeJSONError(w http.ResponseWriter, status int, msg string) {
	writeJSON(w, status, map[string]string{
		"error": msg,
	})
}

func withCORS(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Access-Control-Allow-Origin", "*")
		w.Header().Set("Access-Control-Allow-Methods", "GET, POST, OPTIONS")
		w.Header().Set("Access-Control-Allow-Headers", "Content-Type")
		if r.Method == http.MethodOptions {
			w.WriteHeader(http.StatusNoContent)
			return
		}
		next.ServeHTTP(w, r)
	})
}
