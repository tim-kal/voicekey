#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP_DIR="$ROOT/.build/app/VoiceKey.app"
DIST_DIR="$ROOT/dist"
VERSION="0.1.1"
ZIP_PATH="$DIST_DIR/VoiceKey-$VERSION-macos.zip"

cd "$ROOT"

VOICEKEY_CODESIGN_IDENTITY="${VOICEKEY_CODESIGN_IDENTITY:--}" "$ROOT/scripts/build_app.sh" >/dev/null

rm -rf "$DIST_DIR"
mkdir -p "$DIST_DIR"

ditto -c -k --keepParent "$APP_DIR" "$ZIP_PATH"

echo "$ZIP_PATH"
