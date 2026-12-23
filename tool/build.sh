#!/bin/sh
set -e
cd "$(dirname "$0")/.."
if [ ! -f config/private.json ]; then
  echo "config/private.json is missing. Copy config/example.json and fill it in." >&2
  exit 1
fi
case "$1" in
  android) flutter build apk --release --target-platform android-arm64 --dart-define-from-file=config/private.json ;;
  mac) flutter build macos --release --dart-define-from-file=config/private.json ;;
  *) echo "Usage: tool/build.sh android|mac" >&2; exit 1 ;;
esac
