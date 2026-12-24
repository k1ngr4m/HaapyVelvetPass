package transport

import (
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"testing"
	"time"

	"velvetpass/server/internal/engine"
	"velvetpass/server/internal/engine/avalon"
	"velvetpass/server/internal/room"
	"velvetpass/server/internal/tts"
	"velvetpass/server/internal/version"
)

func TestHandleHealthIncludesVersionMetadata(t *testing.T) {
	registry := engine.NewRegistry()
	registry.Register(avalon.NewEngine())
	manager := room.NewManager(registry, time.Minute)
	defer manager.Shutdown()

	srv := NewServer(manager, registry)
	req := httptest.NewRequest(http.MethodGet, "/health", nil)
	rec := httptest.NewRecorder()
	srv.Handler().ServeHTTP(rec, req)

	if rec.Code != http.StatusOK {
		t.Fatalf("expected status 200, got %d", rec.Code)
	}

	var payload struct {
		Status    string `json:"status"`
		Service   string `json:"service"`
		Version   string `json:"version"`
		GitCommit string `json:"gitCommit"`
		BuildTime string `json:"buildTime"`
	}
	if err := json.Unmarshal(rec.Body.Bytes(), &payload); err != nil {
		t.Fatalf("decode health response: %v", err)
	}
	if payload.Status != "ok" || payload.Service != "velvetpass-server" {
		t.Fatalf("unexpected health status/service: %+v", payload)
	}
	if payload.Version != version.Version {
		t.Fatalf("expected version %q, got %q", version.Version, payload.Version)
	}
	if payload.GitCommit != version.GitCommit {
		t.Fatalf("expected gitCommit %q, got %q", version.GitCommit, payload.GitCommit)
	}
	if payload.BuildTime != version.BuildTime {
		t.Fatalf("expected buildTime %q, got %q", version.BuildTime, payload.BuildTime)
	}
}

func TestWSClientConcurrentSendAndCloseNoPanic(t *testing.T) {
	client := newWSClient(nil)
	client.pumpStarted = true // avoid nil conn Close in unit test without socket

	done := make(chan struct{})
	go func() {
		defer close(done)
		for i := 0; i < 200; i++ {
			client.Send([]byte(`{"type":"pong"}`))
		}
	}()

	time.Sleep(1 * time.Millisecond)
	client.Close()
	<-done

	if client.Send([]byte(`{"type":"pong"}`)) {
		t.Fatalf("expected Send after Close to return false")
	}
}

func TestHandleRoomTTSDisabledAndNotFound(t *testing.T) {
	registry := engine.NewRegistry()
	registry.Register(avalon.NewEngine())
	manager := room.NewManager(registry, time.Minute)
	defer manager.Shutdown()

	hub, err := manager.CreateRoom(avalon.GameID, "host-1")
	if err != nil {
		t.Fatalf("create room: %v", err)
	}

	srv := NewServer(manager, registry)
	// Without TTS configured -> 503
	req := httptest.NewRequest(http.MethodGet, "/api/v1/rooms/"+hub.Code()+"/tts?cue=1&line=0", nil)
	rec := httptest.NewRecorder()
	srv.Handler().ServeHTTP(rec, req)
	if rec.Code != http.StatusServiceUnavailable {
		t.Fatalf("expected 503 when tts disabled, got %d", rec.Code)
	}

	// With TTS configured but no game started yet -> 404 for unknown cue
	svc := tts.NewService(tts.Config{APIKey: "fake", CacheDir: t.TempDir()})
	srv.SetTTS(svc)
	req2 := httptest.NewRequest(http.MethodGet, "/api/v1/rooms/"+hub.Code()+"/tts?cue=1&line=0", nil)
	rec2 := httptest.NewRecorder()
	srv.Handler().ServeHTTP(rec2, req2)
	if rec2.Code != http.StatusNotFound {
		t.Fatalf("expected 404 when cue not found, got %d", rec2.Code)
	}
}
