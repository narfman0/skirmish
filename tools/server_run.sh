#!/bin/bash
# Runs the game server headless from this project (WebSocket, docs/online.md):
#   tools/server_run.sh [port] [more options, e.g. bind=127.0.0.1]
# Listens on every address by default; port 47000 unless given.
set -euo pipefail
cd "$(dirname "$0")/.."
PORT="${1:-47000}"
shift || true
exec tools/client_godot.sh --headless -s res://server/server_main.gd -- "port=$PORT" "$@"
