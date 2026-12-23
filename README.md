# Djoutik TV

A personal IPTV player for Android phones, foldables and Mac, in English and
French. It plays movies, series and live channels from your own Xtream or M3U
subscription. No playlists, channels or videos are included.

- Profiles, My List, resume, search that tolerates typos
- Suggestions computed on the device from what you watch and rate
- Live TV with a guide and replays, downloads, audio and subtitle choice
- Optional encrypted sync between devices through your own Supabase project

## Build

Requires Flutter 3.44.8.

1. For sync, create a Supabase project and run
   `supabase/migrations/0001_sync.sql` in its SQL editor.
2. Copy `config/example.json` to `config/private.json` and enter your project
   address and publishable key. Never use the secret key.
3. Run `tool/build.sh android` or `tool/build.sh mac`.

Without `config/private.json`, `flutter run` works and sync is turned off.

## Test

`flutter test` runs the unit tests. The end-to-end test in `integration_test/`
needs an Android emulator and the server in `tool/mock_server/`.
