package tts

import (
	"bytes"
	"context"
	"encoding/hex"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"sync"
	"sync/atomic"
	"testing"
	"time"
)

func TestSynthesizeCachesToDiskAndDeduplicatesConcurrentCalls(t *testing.T) {
	fakeMP3 := []byte("ID3-fake-mp3-audio-payload")
	var upstreamCalls atomic.Int32

	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if r.URL.Path != "/v1/t2a_v2" {
			t.Errorf("unexpected path: %s", r.URL.Path)
			w.WriteHeader(http.StatusNotFound)
			return
		}
		if got := r.Header.Get("Authorization"); got != "Bearer test-key" {
			t.Errorf("unexpected auth header: %s", got)
			w.WriteHeader(http.StatusUnauthorized)
			return
		}
		var req t2aRequest
		if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
			t.Errorf("decode request: %v", err)
			w.WriteHeader(http.StatusBadRequest)
			return
		}
		if req.Model != DefaultModel || req.VoiceSetting.VoiceID != DefaultVoiceID {
			t.Errorf("unexpected model/voice: %s / %s", req.Model, req.VoiceSetting.VoiceID)
		}

		upstreamCalls.Add(1)
		time.Sleep(40 * time.Millisecond)

		w.Header().Set("Content-Type", "application/json")
		_ = json.NewEncoder(w).Encode(map[string]any{
			"data": map[string]any{
				"audio":  hex.EncodeToString(fakeMP3),
				"status": 2,
			},
			"base_resp": map[string]any{
				"status_code": 0,
				"status_msg":  "success",
			},
		})
	}))
	defer srv.Close()

	cacheDir := t.TempDir()
	svc := NewService(Config{
		APIKey:   "test-key",
		APIBase:  srv.URL,
		CacheDir: cacheDir,
	})

	// 8 concurrent callers requesting the exact same line should hit MiniMax once.
	var wg sync.WaitGroup
	for i := 0; i < 8; i++ {
		wg.Add(1)
		go func() {
			defer wg.Done()
			got, err := svc.Synthesize(context.Background(), "天黑请闭眼。")
			if err != nil {
				t.Errorf("Synthesize failed: %v", err)
				return
			}
			if !bytes.Equal(got, fakeMP3) {
				t.Errorf("unexpected audio bytes: %q", string(got))
			}
		}()
	}
	wg.Wait()

	if n := upstreamCalls.Load(); n != 1 {
		t.Fatalf("expected 1 upstream call, got %d", n)
	}

	// Second call after completion must hit disk cache with zero upstream calls.
	got, err := svc.Synthesize(context.Background(), "天黑请闭眼。")
	if err != nil {
		t.Fatalf("cached Synthesize failed: %v", err)
	}
	if !bytes.Equal(got, fakeMP3) {
		t.Fatalf("unexpected cached bytes: %q", string(got))
	}
	if n := upstreamCalls.Load(); n != 1 {
		t.Fatalf("expected disk cache hit (still 1 upstream call), got %d", n)
	}

	// Verify file actually exists on disk.
	key := svc.cacheKey("天黑请闭眼。")
	diskPath := filepath.Join(cacheDir, key[:2], key+".mp3")
	if _, err := os.Stat(diskPath); err != nil {
		t.Fatalf("expected cache file at %s: %v", diskPath, err)
	}
}

func TestSynthesizeDisabledWhenAPIKeyMissing(t *testing.T) {
	svc := NewService(Config{CacheDir: t.TempDir()})
	if svc.Enabled() {
		t.Fatal("expected service to be disabled without API key")
	}
	if _, err := svc.Synthesize(context.Background(), "你好"); err != ErrDisabled {
		t.Fatalf("expected ErrDisabled, got %v", err)
	}
}
