#!/usr/bin/env bash
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
WEB="$ROOT/web"
OUT=$(realpath -m "${1:-$ROOT/_site}")
GENOME="$ROOT/Laboratory 3/GCF_002194405.1_ViralProj390412_genomic.fna"
FONTS=(LiberationSans-Regular LiberationSans-Bold LiberationSerif-Bold LiberationSerif-Italic LiberationMono-Regular)
FONT_DIR=$(dirname "$(find /usr/share/fonts -name LiberationMono-Regular.ttf | head -1)")

[ -d "$WEB/node_modules" ] || (cd "$WEB" && npm install --no-audit --no-fund)

rm -rf "$OUT"
mkdir -p "$OUT/vendor/wasmoon" "$OUT/labs" "$OUT/play"
cp "$WEB/index.html" "$WEB/style.css" "$WEB/site.js" "$OUT/"
cp "$WEB/node_modules/wasmoon/dist/index.js" "$WEB/node_modules/wasmoon/dist/glue.wasm" "$OUT/vendor/wasmoon/"

WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

manifest=()
for dir in "$ROOT"/Laboratory\ *; do
    n=${dir##*Laboratory }
    [ -f "$dir/notes.md" ] || continue
    mkdir -p "$OUT/labs/$n"
    cp "$dir/notes.md" "$OUT/labs/$n/"
    if [ -f "$dir/main.lua" ]; then
        pkg="$WORK/$n"
        mkdir -p "$pkg/fonts"
        cp "$dir"/*.lua "$GENOME" "$pkg/"
        for font in "${FONTS[@]}"; do cp "$FONT_DIR/$font.ttf" "$pkg/fonts/"; done
        (cd "$pkg" && zip -qr "$WORK/$n.love" .)
        (cd "$WEB" && npx love.js -c -t "Laboratory $n" "$WORK/$n.love" "$OUT/play/$n")
        rm -rf "$OUT/play/$n/theme"
        sed "s/{{TITLE}}/Laboratory $n/" "$WEB/player.html" > "$OUT/play/$n/index.html"
        manifest+=("{\"n\": $n, \"app\": true}")
    else
        files=()
        for file in "$dir"/Exercise*.lua; do
            cp "$file" "$OUT/labs/$n/"
            files+=("\"$(basename "$file")\"")
        done
        cp "$dir"/*.fna "$OUT/labs/$n/" 2>/dev/null || true
        manifest+=("{\"n\": $n, \"files\": [$(IFS=,; echo "${files[*]}")]}")
    fi
done

printf '[%s]\n' "$(IFS=,; echo "${manifest[*]}")" > "$OUT/labs.json"
echo "Built $OUT"
