#!/usr/bin/env bash
# Build the web version for a claude.ai artifact.
# The engine (38 MB) is over the host's per-file limit, so the engine and the game data are
# gzipped and split into parts under 14 MiB, named .wasm; web/index.html joins and unzips them
# (this script writes the list of parts into it).
# Usage: tools/pack_web.sh OUT_DIR
set -euo pipefail
OUT=${1:?output folder}
HERE=$(cd "$(dirname "$0")/.." && pwd)
EXP=$(mktemp -d)
mkdir -p "$OUT"
godot --headless --path "$HERE" --import >/dev/null 2>&1 || true
godot --headless --path "$HERE" --export-release "Web" "$EXP/index.html"
cp "$EXP/index.js" "$EXP/index.audio.worklet.js" "$EXP/index.audio.position.worklet.js" "$OUT/"
cp "$HERE/web/index.html" "$HERE/web/inter.woff2" "$HERE/assets/fonts/LICENSE_OFL.txt" "$OUT/"
for pair in "index.wasm engine" "index.pck data"; do
	set -- $pair
	gzip -9 -n -c "$EXP/$1" > "$EXP/$2.gz"
	split -b 14680064 -d -a 1 "$EXP/$2.gz" "$OUT/$2-"
	for f in "$OUT/$2"-?; do mv "$f" "$f.wasm"; done
done
W=$(stat -c %s "$EXP/index.wasm")
P=$(stat -c %s "$EXP/index.pck")
sed -i "s/const SIZES = {[^}]*};/const SIZES = { \"index.wasm\": $W, \"index.pck\": $P };/" "$OUT/index.html"
# every part of each file, in order, so the page joins them all however many there are
list() { (cd "$OUT" && ls "$1"-?.wasm | sed 's/.*/"&"/' | paste -sd, | sed 's/,/, /g'); }
sed -i "s/const PARTS = {[^}]*};/const PARTS = { \"index.wasm\": [$(list engine)], \"index.pck\": [$(list data)] };/" "$OUT/index.html"
echo "Packed into $OUT"
ls -la "$OUT"
