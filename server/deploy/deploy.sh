#!/usr/bin/env bash
set -euo pipefail

REMOTE_HOST="${REMOTE_HOST:-ubuntu@49.235.23.27}"
REMOTE_DIR="/opt/velvetpass"
PORT="${PORT:-18421}"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
SERVER_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"

echo "==> Cross-compiling VelvetPass Go server for linux/amd64..."
cd "$SERVER_DIR"
mkdir -p build

GIT_COMMIT="$(git -C "$SERVER_DIR" rev-parse --short HEAD 2>/dev/null || echo "unknown")"
if ! git -C "$SERVER_DIR" diff --quiet -- "$SERVER_DIR" 2>/dev/null; then
  GIT_COMMIT="${GIT_COMMIT}-dirty"
fi
BUILD_TIME="$(date -u +"%Y-%m-%dT%H:%M:%SZ")"

LDFLAGS="-s -w"
LDFLAGS="${LDFLAGS} -X velvetpass/server/internal/version.GitCommit=${GIT_COMMIT}"
LDFLAGS="${LDFLAGS} -X velvetpass/server/internal/version.BuildTime=${BUILD_TIME}"
if [[ -n "${VERSION:-}" ]]; then
  LDFLAGS="${LDFLAGS} -X velvetpass/server/internal/version.Version=${VERSION}"
fi

echo "==> Build metadata: commit=${GIT_COMMIT}, built=${BUILD_TIME}${VERSION:+, version=${VERSION}}"
CGO_ENABLED=0 GOOS=linux GOARCH=amd64 go build -ldflags="$LDFLAGS" -o build/velvetpass-server ./cmd/server

echo "==> Preparing remote directory on $REMOTE_HOST..."
ssh "$REMOTE_HOST" "
  sudo mkdir -p $REMOTE_DIR $REMOTE_DIR/tts-cache &&
  sudo chown -R ubuntu:ubuntu $REMOTE_DIR &&
  if [ ! -f $REMOTE_DIR/.env ]; then
    cat <<'EOF' > $REMOTE_DIR/.env
# MiniMax TTS configuration (fill MINIMAX_API_KEY and restart velvetpass.service)
MINIMAX_API_KEY=
MINIMAX_API_BASE=https://api.minimaxi.com
MINIMAX_TTS_MODEL=speech-2.8-turbo
MINIMAX_TTS_VOICE_ID=Chinese (Mandarin)_Humorous_Elder
TTS_CACHE_DIR=/opt/velvetpass/tts-cache
EOF
    chmod 600 $REMOTE_DIR/.env
  fi
"

echo "==> Uploading binary and systemd service..."
scp build/velvetpass-server "$REMOTE_HOST:$REMOTE_DIR/velvetpass-server.new"
scp deploy/velvetpass.service "$REMOTE_HOST:/tmp/velvetpass.service"

echo "==> Activating service on port $PORT..."
ssh "$REMOTE_HOST" "
  chmod +x $REMOTE_DIR/velvetpass-server.new &&
  mv -f $REMOTE_DIR/velvetpass-server.new $REMOTE_DIR/velvetpass-server &&
  sudo mv /tmp/velvetpass.service /etc/systemd/system/velvetpass.service &&
  sudo systemctl daemon-reload &&
  sudo systemctl enable velvetpass.service &&
  sudo systemctl restart velvetpass.service &&
  sleep 1 &&
  sudo systemctl --no-pager status velvetpass.service | head -n 15
"

echo "==> Local health check on remote host..."
ssh "$REMOTE_HOST" "curl -sS http://127.0.0.1:$PORT/health"
echo ""
echo "==> Done! Remember to ensure TCP port $PORT is open in your cloud security group."
