#!/bin/sh
set -eu

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_DIR="$ROOT_DIR/.build/release/Docker Stats Menu.app"
ZIP_PATH="$ROOT_DIR/.build/release/DockerStatsMenu.zip"

cd "$ROOT_DIR"
"$ROOT_DIR/scripts/build-app.sh" >/dev/null

if command -v codesign >/dev/null 2>&1; then
  codesign --force --deep --sign - "$APP_DIR"
  codesign --verify --deep --strict "$APP_DIR"
fi

rm -f "$ZIP_PATH"
cd "$(dirname "$APP_DIR")"
ditto -c -k --keepParent "$(basename "$APP_DIR")" "$ZIP_PATH"

echo "$ZIP_PATH"
