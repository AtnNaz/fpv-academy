#!/bin/sh
# Rebuilds the film on macOS: sound, frames (headless Chromium), then MP4 (AVFoundation).
set -e
cd "$(dirname "$0")"; mkdir -p out/frames
[ -d node_modules/three ] || npm install
node audio.js
LIMIT=300 node render.mjs video 4 8
cp encode.swift out/main.swift; swiftc -O out/main.swift -o out/encode
out/encode out/frames out/mix.wav out/film-$$.mp4 60 && mv -f out/film-$$.mp4 FPV-Academy-tanitim.mp4
