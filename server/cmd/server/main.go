package main

import (
	"context"
	"flag"
	"fmt"
	"log"
	"net/http"
	"os"
	"os/signal"
	"syscall"
	"time"

	"velvetpass/server/internal/engine"
	"velvetpass/server/internal/engine/avalon"
	"velvetpass/server/internal/engine/foolkiller"
	"velvetpass/server/internal/room"
	"velvetpass/server/internal/transport"
	"velvetpass/server/internal/tts"
	"velvetpass/server/internal/version"
)

func main() {
	showVersion := flag.Bool("version", false, "print server version and exit")
	flag.Parse()
	if *showVersion {
		fmt.Printf("velvetpass-server %s\n", version.String())
		return
	}
	port := os.Getenv("PORT")
	if port == "" {
		port = "18421"
	}

	registry := engine.NewRegistry()
	registry.Register(avalon.NewEngine())
	registry.Register(foolkiller.NewEngine())

	ttsCfg := tts.ConfigFromEnv()
	ttsSvc := tts.NewService(ttsCfg)
	if ttsSvc.Enabled() {
		log.Printf("MiniMax TTS enabled (model=%s, voice=%s, cacheDir=%s)", ttsSvc.Model(), ttsSvc.VoiceID(), ttsSvc.CacheDir())
	} else {
		log.Printf("MiniMax TTS disabled (set MINIMAX_API_KEY in /opt/velvetpass/.env to enable)")
	}

	manager := room.NewManager(registry, 10*time.Minute)
	if ttsSvc.Enabled() {
		manager.SetVoiceCueListener(ttsSvc.Prewarm)
	}
	srv := transport.NewServer(manager, registry)
	srv.SetTTS(ttsSvc)

	httpServer := &http.Server{
		Addr:              ":" + port,
		Handler:           srv.Handler(),
		ReadHeaderTimeout: 10 * time.Second,
	}

	go func() {
		log.Printf("VelvetPass server %s listening on :%s", version.String(), port)
		if err := httpServer.ListenAndServe(); err != nil && err != http.ErrServerClosed {
			log.Fatalf("server error: %v", err)
		}
	}()

	sigCh := make(chan os.Signal, 1)
	signal.Notify(sigCh, syscall.SIGINT, syscall.SIGTERM)
	<-sigCh

	log.Println("Shutting down VelvetPass server...")
	ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()
	_ = httpServer.Shutdown(ctx)
	manager.Shutdown()
	log.Println("VelvetPass server stopped cleanly.")
}
