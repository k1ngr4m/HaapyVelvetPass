package tts

import (
	"bytes"
	"context"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"log"
	"net/http"
	"os"
	"path/filepath"
	"strings"
	"sync"
	"time"
)

const (
	DefaultAPIBase  = "https://api.minimaxi.com"
	DefaultModel    = "speech-2.8-turbo"
	DefaultVoiceID  = "Chinese (Mandarin)_Humorous_Elder"
	DefaultCacheDir = "/opt/velvetpass/tts-cache"

	maxTextRunes    = 500
	requestTimeout  = 15 * time.Second
	defaultSpeed    = 1.0
	defaultVolume   = 1.0
	defaultPitch    = 0
	defaultSampleHz = 32000
	defaultBitrate  = 128000
	defaultFormat   = "mp3"
)

var (
	ErrDisabled  = errors.New("tts service is not configured (missing MINIMAX_API_KEY)")
	ErrEmptyText = errors.New("tts text is empty")
)

type Config struct {
	APIKey     string
	APIBase    string
	Model      string
	VoiceID    string
	CacheDir   string
	HTTPClient *http.Client
}

func ConfigFromEnv() Config {
	apiBase := strings.TrimRight(strings.TrimSpace(os.Getenv("MINIMAX_API_BASE")), "/")
	if apiBase == "" {
		apiBase = DefaultAPIBase
	}
	model := strings.TrimSpace(os.Getenv("MINIMAX_TTS_MODEL"))
	if model == "" {
		model = DefaultModel
	}
	voiceID := strings.TrimSpace(os.Getenv("MINIMAX_TTS_VOICE_ID"))
	if voiceID == "" {
		voiceID = DefaultVoiceID
	}
	cacheDir := strings.TrimSpace(os.Getenv("TTS_CACHE_DIR"))
	if cacheDir == "" {
		cacheDir = DefaultCacheDir
	}
	return Config{
		APIKey:   strings.TrimSpace(os.Getenv("MINIMAX_API_KEY")),
		APIBase:  apiBase,
		Model:    model,
		VoiceID:  voiceID,
		CacheDir: cacheDir,
	}
}

type flightCall struct {
	done chan struct{}
	data []byte
	err  error
}

type Service struct {
	cfg        Config
	httpClient *http.Client
	diskReady  bool

	mu       sync.Mutex
	inFlight map[string]*flightCall
}

func NewService(cfg Config) *Service {
	if cfg.APIBase == "" {
		cfg.APIBase = DefaultAPIBase
	} else {
		cfg.APIBase = strings.TrimRight(cfg.APIBase, "/")
	}
	if cfg.Model == "" {
		cfg.Model = DefaultModel
	}
	if cfg.VoiceID == "" {
		cfg.VoiceID = DefaultVoiceID
	}
	client := cfg.HTTPClient
	if client == nil {
		client = &http.Client{
			Timeout: requestTimeout,
		}
	}

	diskReady := false
	if cfg.CacheDir != "" {
		if err := os.MkdirAll(cfg.CacheDir, 0o755); err != nil {
			log.Printf("[tts] warning: unable to prepare cache dir %q: %v (will skip disk cache)", cfg.CacheDir, err)
		} else {
			diskReady = true
		}
	}

	return &Service{
		cfg:        cfg,
		httpClient: client,
		diskReady:  diskReady,
		inFlight:   make(map[string]*flightCall),
	}
}

func (s *Service) Enabled() bool {
	return s != nil && s.cfg.APIKey != ""
}

func (s *Service) Model() string {
	if s == nil {
		return ""
	}
	return s.cfg.Model
}

func (s *Service) VoiceID() string {
	if s == nil {
		return ""
	}
	return s.cfg.VoiceID
}

func (s *Service) CacheDir() string {
	if s == nil {
		return ""
	}
	return s.cfg.CacheDir
}

// Prewarm synthesizes a batch of lines asynchronously into the disk cache.
// Lines are processed sequentially in the background so we don't burst upstream.
func (s *Service) Prewarm(lines []string) {
	if !s.Enabled() || len(lines) == 0 {
		return
	}
	copied := make([]string, len(lines))
	copy(copied, lines)
	go func() {
		for _, line := range copied {
			ctx, cancel := context.WithTimeout(context.Background(), requestTimeout)
			_, err := s.Synthesize(ctx, line)
			cancel()
			if err != nil {
				log.Printf("[tts] prewarm failed for %q: %v", truncateForLog(line, 24), err)
				return
			}
		}
	}()
}

// Synthesize returns MP3 audio bytes for the given text, serving from disk cache
// when available and deduplicating concurrent upstream calls via singleflight.
func (s *Service) Synthesize(ctx context.Context, rawText string) ([]byte, error) {
	if !s.Enabled() {
		return nil, ErrDisabled
	}
	text := strings.TrimSpace(rawText)
	if text == "" {
		return nil, ErrEmptyText
	}
	if len([]rune(text)) > maxTextRunes {
		text = string([]rune(text)[:maxTextRunes])
	}

	cacheKey := s.cacheKey(text)
	if data, ok := s.readCache(cacheKey); ok {
		return data, nil
	}

	s.mu.Lock()
	if call, exists := s.inFlight[cacheKey]; exists {
		s.mu.Unlock()
		select {
		case <-call.done:
			return call.data, call.err
		case <-ctx.Done():
			return nil, ctx.Err()
		}
	}
	call := &flightCall{done: make(chan struct{})}
	s.inFlight[cacheKey] = call
	s.mu.Unlock()

	// Use an independent bounded context for the shared upstream synthesis so one
	// caller disconnecting does not abort synthesis for other players in the room.
	synthCtx, cancel := context.WithTimeout(context.Background(), requestTimeout)
	data, err := s.callMiniMax(synthCtx, text)
	cancel()

	if err == nil && len(data) > 0 {
		s.writeCache(cacheKey, data)
	}

	call.data = data
	call.err = err
	close(call.done)

	s.mu.Lock()
	delete(s.inFlight, cacheKey)
	s.mu.Unlock()

	if ctx.Err() != nil {
		return nil, ctx.Err()
	}
	return data, err
}

func (s *Service) cacheKey(text string) string {
	h := sha256.New()
	_, _ = fmt.Fprintf(h, "%s|%s|%.2f|%.2f|%d|%d|%d|%s|%s",
		s.cfg.Model,
		s.cfg.VoiceID,
		defaultSpeed,
		defaultVolume,
		defaultPitch,
		defaultSampleHz,
		defaultBitrate,
		defaultFormat,
		text,
	)
	return hex.EncodeToString(h.Sum(nil))
}

func (s *Service) cachePath(key string) string {
	return filepath.Join(s.cfg.CacheDir, key[:2], key+"."+defaultFormat)
}

func (s *Service) readCache(key string) ([]byte, bool) {
	if !s.diskReady {
		return nil, false
	}
	data, err := os.ReadFile(s.cachePath(key))
	if err != nil || len(data) == 0 {
		return nil, false
	}
	return data, true
}

func (s *Service) writeCache(key string, data []byte) {
	if !s.diskReady || len(data) == 0 {
		return
	}
	target := s.cachePath(key)
	dir := filepath.Dir(target)
	if err := os.MkdirAll(dir, 0o755); err != nil {
		log.Printf("[tts] cache mkdir failed (%s): %v", dir, err)
		return
	}
	tmp, err := os.CreateTemp(dir, "tts-*.tmp")
	if err != nil {
		log.Printf("[tts] cache temp file failed: %v", err)
		return
	}
	tmpName := tmp.Name()
	if _, err := tmp.Write(data); err != nil {
		_ = tmp.Close()
		_ = os.Remove(tmpName)
		return
	}
	if err := tmp.Close(); err != nil {
		_ = os.Remove(tmpName)
		return
	}
	if err := os.Chmod(tmpName, 0o644); err != nil {
		_ = os.Remove(tmpName)
		return
	}
	if err := os.Rename(tmpName, target); err != nil {
		_ = os.Remove(tmpName)
		log.Printf("[tts] cache rename failed: %v", err)
	}
}

type t2aRequest struct {
	Model        string          `json:"model"`
	Text         string          `json:"text"`
	Stream       bool            `json:"stream"`
	OutputFormat string          `json:"output_format"`
	VoiceSetting t2aVoiceSetting `json:"voice_setting"`
	AudioSetting t2aAudioSetting `json:"audio_setting"`
}

type t2aVoiceSetting struct {
	VoiceID string  `json:"voice_id"`
	Speed   float64 `json:"speed"`
	Vol     float64 `json:"vol"`
	Pitch   int     `json:"pitch"`
}

type t2aAudioSetting struct {
	SampleRate int    `json:"sample_rate"`
	Bitrate    int    `json:"bitrate"`
	Format     string `json:"format"`
	Channel    int    `json:"channel"`
}

type t2aResponse struct {
	Data struct {
		Audio  string `json:"audio"`
		Status int    `json:"status"`
	} `json:"data"`
	BaseResp struct {
		StatusCode int    `json:"status_code"`
		StatusMsg  string `json:"status_msg"`
	} `json:"base_resp"`
}

func (s *Service) callMiniMax(ctx context.Context, text string) ([]byte, error) {
	payload := t2aRequest{
		Model:        s.cfg.Model,
		Text:         text,
		Stream:       false,
		OutputFormat: "hex",
		VoiceSetting: t2aVoiceSetting{
			VoiceID: s.cfg.VoiceID,
			Speed:   defaultSpeed,
			Vol:     defaultVolume,
			Pitch:   defaultPitch,
		},
		AudioSetting: t2aAudioSetting{
			SampleRate: defaultSampleHz,
			Bitrate:    defaultBitrate,
			Format:     defaultFormat,
			Channel:    1,
		},
	}
	body, err := json.Marshal(payload)
	if err != nil {
		return nil, err
	}

	endpoint := s.cfg.APIBase + "/v1/t2a_v2"
	req, err := http.NewRequestWithContext(ctx, http.MethodPost, endpoint, bytes.NewReader(body))
	if err != nil {
		return nil, err
	}
	req.Header.Set("Authorization", "Bearer "+s.cfg.APIKey)
	req.Header.Set("Content-Type", "application/json")

	resp, err := s.httpClient.Do(req)
	if err != nil {
		return nil, fmt.Errorf("minimax request failed: %w", err)
	}
	defer resp.Body.Close()

	respBody, err := io.ReadAll(io.LimitReader(resp.Body, 16*1024*1024))
	if err != nil {
		return nil, fmt.Errorf("minimax read body failed: %w", err)
	}
	if resp.StatusCode != http.StatusOK {
		return nil, fmt.Errorf("minimax status %d: %s", resp.StatusCode, truncateForLog(string(respBody), 200))
	}

	var parsed t2aResponse
	if err := json.Unmarshal(respBody, &parsed); err != nil {
		return nil, fmt.Errorf("minimax decode json failed: %w", err)
	}
	if parsed.BaseResp.StatusCode != 0 {
		return nil, fmt.Errorf("minimax api error %d: %s", parsed.BaseResp.StatusCode, parsed.BaseResp.StatusMsg)
	}
	if parsed.Data.Audio == "" {
		return nil, errors.New("minimax returned empty audio")
	}

	audioBytes, err := hex.DecodeString(parsed.Data.Audio)
	if err != nil {
		return nil, fmt.Errorf("minimax decode audio hex failed: %w", err)
	}
	if len(audioBytes) == 0 {
		return nil, errors.New("minimax decoded empty audio")
	}
	return audioBytes, nil
}

func truncateForLog(s string, maxRunes int) string {
	r := []rune(s)
	if len(r) <= maxRunes {
		return s
	}
	return string(r[:maxRunes]) + "..."
}
