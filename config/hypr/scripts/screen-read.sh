#!/usr/bin/env bash
# Super+G: drag-select a screen region, OCR it, read it aloud with Piper.
# Super+J (screen-read-stop.sh) stops speech. Speed (words/min, 200 = normal pace)
# lives in ~/.config/screen-read/speed — see screen-read-speed.sh.
set -u

dir="$(dirname "$(readlink -f "$0")")"
run="${XDG_RUNTIME_DIR:-/tmp}"
out="$run/screen-read.txt"
pidfile="$run/screen-read.pid"
speedfile="$HOME/.config/screen-read/speed"
voice="$HOME/.local/share/piper-voices/en_US-lessac-medium.onnx"

region=$(slurp) || exit 0   # Esc / right-click cancels the selection

# Tesseract misreads small screen text (I -> T, l -> |, m -> n). Upscale 3x and
# convert to grayscale; invert light-on-dark regions, since it expects dark-on-light.
img="$run/screen-read.png"
grim -g "$region" "$img"
mean=$(magick "$img" -colorspace Gray -format '%[fx:mean]' info:)
invert=""
awk -v m="$mean" 'BEGIN { exit !(m < 0.5) }' && invert="-negate"
magick "$img" -filter Lanczos -resize 300% -colorspace Gray $invert "$img"

text=$(tesseract "$img" stdout -l eng 2>/dev/null | python3 -c '
import re, sys
t = sys.stdin.read()
t = re.sub(r"(?<![\w|])\|(?![\w|])", "I", t)   # a lone capital I read as a pipe
t = re.sub(r"-\n(?=\w)", "", t)          # re-join words hyphenated across lines
t = re.sub(r"(?<!\n)\n(?!\n)", " ", t)   # single newlines -> spaces, keep paragraphs
t = re.sub(r"[ \t]+", " ", t)
print(t.strip())
')

if [ -z "$text" ]; then
    notify-send "Screen read" "No text found in that region"
    exit 1
fi

printf '%s\n' "$text" > "$out"
notify-send "Screen read" "$(printf '%s' "$text" | head -c 200)"

"$dir/screen-read-stop.sh"   # new text is ready — now cut off any previous speech

speed=$(cat "$speedfile" 2>/dev/null || echo 200)
scale=$(awk -v s="$speed" 'BEGIN { printf "%.3f", 200 / s }')   # Piper: smaller = faster

setsid sh -c 'piper -m "$1" --length-scale "$2" --output-raw < "$3" 2>/dev/null |
    paplay --raw --rate=22050 --channels=1 --format=s16le' _ "$voice" "$scale" "$out" &
echo $! > "$pidfile"
