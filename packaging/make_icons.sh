#!/usr/bin/env bash
# Draws the IRONLOG icon at every size Linux and Android need (ImageMagick).
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT

# A barbell on a 1024 grid: the bar, then plates as notches of rising height.
mark="roundrectangle 128,490 896,534 22,22 \
 roundrectangle 196,412 244,612 20,20 roundrectangle 262,318 326,706 24,24 roundrectangle 344,222 418,802 26,26 \
 roundrectangle 606,222 680,802 26,26 roundrectangle 698,318 762,706 24,24 roundrectangle 780,412 828,612 20,20"

magick -size 1024x1024 xc:none -fill '#141616' -draw "roundrectangle 32,32 992,992 212,212" \
  -fill none -stroke '#2B302E' -strokewidth 8 -draw "roundrectangle 36,36 988,988 208,208" \
  -stroke none -fill '#B4DC4E' -draw "$mark" "$tmp/full.png"

for s in 16 24 32 48 64 128 256 512; do
  magick "$tmp/full.png" -filter Lanczos -resize ${s}x${s} "packaging/icons/$s.png"
done

res=android/app/src/main/res
if [ -d "$res" ]; then
  for p in mdpi:48 hdpi:72 xhdpi:96 xxhdpi:144 xxxhdpi:192; do
    mkdir -p "$res/mipmap-${p%%:*}"
    magick "$tmp/full.png" -filter Lanczos -resize "${p##*:}x${p##*:}" "$res/mipmap-${p%%:*}/ic_launcher.png"
  done
fi
