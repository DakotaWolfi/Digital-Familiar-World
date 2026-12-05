#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
cache="${GODOT_CACHE_DIR:-$PWD/.godot-ci}"
godot="$(GODOT_CACHE_DIR="$cache" bash scripts/setup-godot.sh all)"
version="$(cat VERSION)"
mkdir -p build/native build/distribution
touch build/.gdignore
"$godot" --headless --path . --editor --import --quit
"$godot" --headless --path . --export-release "Linux x86_64" "$PWD/build/native/DigitalFamiliarWorld.x86_64"
"$godot" --headless --path . --export-release "Windows x64" "$PWD/build/native/DigitalFamiliarWorld.exe"
"$godot" --headless --path . --export-release "Linux ARM64" "$PWD/build/native/DigitalFamiliarWorld.arm64"
chmod +x build/native/DigitalFamiliarWorld.x86_64 build/native/DigitalFamiliarWorld.arm64
cp LICENSE build/native/LICENSE.txt
cp "$cache/Godot-LICENSE.txt" "$cache/Godot-COPYRIGHT.txt" build/native/
cp README.md build/native/README.md
notices=(LICENSE.txt Godot-LICENSE.txt Godot-COPYRIGHT.txt README.md)

tar -czf "build/distribution/DigitalFamiliarWorld-$version-linux-x64.tar.gz" -C build/native DigitalFamiliarWorld.x86_64 "${notices[@]}"
tar -czf "build/distribution/DigitalFamiliarWorld-$version-linux-arm64-experimental.tar.gz" -C build/native DigitalFamiliarWorld.arm64 "${notices[@]}"
(
  cd build/native
  zip -q "../distribution/DigitalFamiliarWorld-$version-windows-x64.zip" DigitalFamiliarWorld.exe "${notices[@]}"
)
