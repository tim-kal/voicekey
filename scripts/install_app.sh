#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP_DIR="$ROOT/.build/app/VoiceKey.app"

"$ROOT/scripts/build_app.sh" >/dev/null
pkill -x VoiceKey 2>/dev/null || true
rm -rf /Applications/VoiceKey.app
cp -R "$APP_DIR" /Applications/VoiceKey.app
open -n /Applications/VoiceKey.app

echo "/Applications/VoiceKey.app"
