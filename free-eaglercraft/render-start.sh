#!/usr/bin/env bash
# Render injects PORT (default 10000) and routes HTTPS/WSS there.
# itzg uses SERVER_PORT for the Minecraft listener; point it at Render's port.
set -euo pipefail

: "${PORT:=10000}"
export SERVER_PORT="${PORT}"
export ENABLE_AUTOPAUSE="false"
export ENABLE_AUTOSTOP="false"

exec /image/scripts/start "$@"
