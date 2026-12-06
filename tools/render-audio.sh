#!/bin/sh
# Renders the game's synthesized music and sound effects to WAV files.
# Usage: tools/render-audio.sh [output-folder]   (default: build/audio-preview)
set -e
root="$(cd "$(dirname "$0")/.." && pwd)"
out="${1:-$root/build/audio-preview}"
bin="$root/build/audio-preview-tool"
cache="$root/build/swift-cache"
mkdir -p "$cache"
# Keep compiler caches inside build/ so the script also works in sandboxes.
export TMPDIR="$cache" CLANG_MODULE_CACHE_PATH="$cache"
swiftc -O -module-cache-path "$cache" -o "$bin" "$root"/Honeycomb/Rhythm/*.swift "$root/tools/main.swift"
"$bin" "$out"
