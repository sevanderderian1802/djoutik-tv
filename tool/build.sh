#!/bin/sh
set -e
cd "$(dirname "$0")/.."
if [ ! -f config/private.json ]; then
  echo "config/private.json is missing. Copy config/example.json and fill it in." >&2
  exit 1
fi
options="--dart-define-from-file=config/private.json --obfuscate --split-debug-info=build/symbols/$1"
case "$1" in
  android) flutter build apk --release --target-platform android-arm64 $options ;;
  tv) flutter build apk --release --target-platform android-arm,android-arm64 $options ;;
  mac) flutter build macos --release $options ;;
  *) echo "Usage: tool/build.sh android|tv|mac" >&2; exit 1 ;;
esac
