#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
cache="${GODOT_CACHE_DIR:-$PWD/.godot-ci}"
godot="$(GODOT_CACHE_DIR="$cache" bash scripts/setup-godot.sh web)"
mkdir -p build/web
touch build/.gdignore
"$godot" --headless --path . --editor --import --quit
"$godot" --headless --path . --export-release "Web" "$PWD/build/web/index.html"
cp LICENSE build/web/LICENSE.txt
cp "$cache/Godot-LICENSE.txt" "$cache/Godot-COPYRIGHT.txt" build/web/
