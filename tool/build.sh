#!/bin/sh
set -e
cd "$(dirname "$0")/.."
case "$1" in
  android|tv) platform=android ;;
  mac) platform=macos ;;
  *) echo "Usage: tool/build.sh android|tv|mac" >&2; exit 1 ;;
esac
if [ ! -f config/private.json ]; then
  echo "config/private.json is missing. Copy config/example.json and fill it in." >&2
  exit 1
fi

icon="config/icon/$platform"
saved="build/icon-saved-$platform"
restore() {
  [ -d "$saved" ] || return 0
  (cd "$icon" && find . -type f) | while read -r f; do
    if [ -f "$saved/$f" ]; then
      cp "$saved/$f" "$platform/$f"
    else
      rm -f "$platform/$f"
      rmdir "$(dirname "$platform/$f")" 2>/dev/null || true
    fi
  done
  rm -rf "$saved"
}
if [ -d "$icon" ]; then
  restore
  rm -rf "$saved.new"
  mkdir -p "$saved.new"
  trap restore EXIT
  trap 'exit 130' INT TERM
  (cd "$icon" && find . -type f) | while read -r f; do
    if [ -f "$platform/$f" ]; then
      mkdir -p "$(dirname "$saved.new/$f")"
      cp "$platform/$f" "$saved.new/$f"
    fi
    mkdir -p "$(dirname "$platform/$f")"
  done
  mv "$saved.new" "$saved"
  cp -R "$icon/." "$platform/"
fi

options="--dart-define-from-file=config/private.json --obfuscate --split-debug-info=build/symbols/$1"
case "$1" in
  android) flutter build apk --release --target-platform android-arm64 $options ;;
  tv) flutter build apk --release --target-platform android-arm,android-arm64 $options ;;
  mac) flutter build macos --release $options ;;
esac
