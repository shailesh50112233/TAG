#!/usr/bin/env bash
# Downloads the two offline speech models Auto mode uses into the Android
# assets (they are too big for git). Run once before building.
# Models: https://alphacephei.com/vosk/models (Apache 2.0)
set -euo pipefail
dest="$(cd "$(dirname "$0")/.." && pwd)/android/app/src/main/assets/models"
fetch() { # lang name sha256
  if [ -f "$dest/$1/am/final.mdl" ] || [ -f "$dest/$1/final.mdl" ]; then echo "$1: already there"; return; fi
  local tmp; tmp="$(mktemp -d)"
  curl -fsSL --retry 5 --retry-all-errors -o "$tmp/m.zip" "https://alphacephei.com/vosk/models/$2.zip"
  echo "$3  $tmp/m.zip" | sha256sum -c -
  unzip -q "$tmp/m.zip" -d "$tmp"
  mkdir -p "$dest"; rm -rf "${dest:?}/$1"; mv "$tmp/$2" "$dest/$1"; rm -rf "$tmp"
  echo "$1: ok"
}
fetch en vosk-model-small-en-in-0.4 20663dcac4d5cb783a579c54d98339344a688e4ec6e1b4a4b059fd1235454cc7
fetch hi vosk-model-small-hi-0.22 7c50a10866889f0ac21d912c20537a055a597ed09fc1d3e5bcd798f9f0017e48
