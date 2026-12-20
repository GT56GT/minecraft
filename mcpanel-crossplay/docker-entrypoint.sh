#!/bin/sh
# Starts playitd (outbound tunnels) and McPanel (panel on Render's $PORT) in one container.
# Runs as root only long enough to take ownership of Render's root-owned disk mount,
# then drops to the unprivileged mcpanel user (UID 1000) for both processes.
set -eu

DATA_DIR="${MCPANEL_DATA:-/data}"
PORT="${PORT:-10000}"
export MCPANEL_DATA="$DATA_DIR"
export MCPANEL_ADDR=":${PORT}"

if [ "$(id -u)" = "0" ]; then
  mkdir -p "$DATA_DIR"
  # Render mounts persistent disks root-owned. Chown the mount point; files
  # already inside keep the mcpanel ownership from previous boots.
  chown mcpanel:mcpanel "$DATA_DIR"
  exec gosu mcpanel "$0" "$@"
fi

if [ ! -w "$DATA_DIR" ]; then
  echo "[entrypoint] $DATA_DIR is not writable by uid $(id -u); check the Render disk mount" >&2
  exit 1
fi

mkdir -p "$DATA_DIR/playit/certs"

PLAYIT_PID=""
if [ -n "${PLAYIT_SECRET_KEY:-}" ]; then
  /usr/local/bin/playitd \
    --secret="${PLAYIT_SECRET_KEY}" \
    --platform-docker \
    --socket-path "$DATA_DIR/playit/playit.sock" \
    --cert-dir "$DATA_DIR/playit/certs" &
  PLAYIT_PID=$!
  echo "[entrypoint] playitd started (pid $PLAYIT_PID)"
else
  echo "[entrypoint] PLAYIT_SECRET_KEY is not set: playitd not started, game traffic will not be tunneled" >&2
fi

/usr/local/bin/mcpanel -data "$DATA_DIR" -addr "$MCPANEL_ADDR" &
PANEL_PID=$!
echo "[entrypoint] mcpanel listening on ${MCPANEL_ADDR} (pid $PANEL_PID)"

SHUTTING_DOWN=0
shutdown() {
  if [ "$SHUTTING_DOWN" = "1" ]; then
    return
  fi
  SHUTTING_DOWN=1
  echo "[entrypoint] stopping: giving McPanel time to save every world"
  if kill -0 "$PANEL_PID" 2>/dev/null; then
    kill -TERM "$PANEL_PID" 2>/dev/null || true
    wait "$PANEL_PID" 2>/dev/null || true
  fi
  if [ -n "$PLAYIT_PID" ] && kill -0 "$PLAYIT_PID" 2>/dev/null; then
    kill -TERM "$PLAYIT_PID" 2>/dev/null || true
    wait "$PLAYIT_PID" 2>/dev/null || true
  fi
  exit 0
}
trap shutdown TERM INT

if wait "$PANEL_PID"; then
  STATUS=0
else
  STATUS=$?
fi
if [ "$SHUTTING_DOWN" = "1" ]; then
  exit 0
fi

echo "[entrypoint] mcpanel exited with status $STATUS; stopping playitd"
if [ -n "$PLAYIT_PID" ] && kill -0 "$PLAYIT_PID" 2>/dev/null; then
  kill -TERM "$PLAYIT_PID" 2>/dev/null || true
  wait "$PLAYIT_PID" 2>/dev/null || true
fi
exit "$STATUS"
