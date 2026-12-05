#!/usr/bin/env bash
# Install only the pinned editor and template files used by these exports.
set -euo pipefail

version=4.7.2
release="https://github.com/godotengine/godot-builds/releases/download/${version}-stable"
cache="${GODOT_CACHE_DIR:-$PWD/.godot-ci}"
templates="${XDG_DATA_HOME:-$HOME/.local/share}/godot/export_templates/$version.stable"
editor="Godot_v${version}-stable_linux.x86_64"
mkdir -p "$cache" "$templates"
cache="$(cd "$cache" && pwd)"

case "${1:-all}" in
  web) files=(web_nothreads_release.zip) ;;
  all) files=(web_nothreads_release.zip linux_release.x86_64 linux_release.arm64 windows_release_x86_64.exe) ;;
  *) printf 'Use web or all.\n' >&2; exit 2 ;;
esac
files+=(version.txt)

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
download() {
  curl --proto '=https' --tlsv1.2 -fsSL --retry 3 "$1" -o "$2"
}
verify() {
  printf '%s  %s\n' "$1" "$2" | sha512sum -c --status
}

godot="${GODOT_BIN:-$cache/$editor}"
if [[ ! -x "$godot" ]]; then
  download "$release/$editor.zip" "$work/editor.zip"
  verify 9aa00f7a605200940bce3027a567b782f49bd8e940dd06ae9e987bd65aee1b1467edd56ed84fcdcbdd44354bf613bdbb4e5d2913e925850368e150c59ed54c65 "$work/editor.zip"
  unzip -qo "$work/editor.zip" -d "$cache"
fi
[[ "$("$godot" --version)" == "$version.stable.official."* ]]

missing=()
for file in "${files[@]}"; do
  [[ -s "$templates/$file" ]] || missing+=("templates/$file")
done
if (("${#missing[@]}")); then
  archive="${GODOT_TEMPLATE_ARCHIVE:-$work/templates.tpz}"
  if [[ ! -f "$archive" ]]; then
    download "$release/Godot_v${version}-stable_export_templates.tpz" "$archive"
  fi
  verify ca4d71c4d7b81dfc15d1a98baa07534aa95b03fdda78a0075b06672e1648d2e5f40980c9adc28d23e1b92e732ee7bf3461997aa804af74ec2fcd7a93ccb84079 "$archive"
  unzip -qoj "$archive" "${missing[@]}" -d "$templates"
fi

for name in LICENSE COPYRIGHT; do
  if [[ ! -s "$cache/Godot-$name.txt" ]]; then
    download "https://raw.githubusercontent.com/godotengine/godot/$version-stable/$name.txt" "$work/$name.txt"
    mv "$work/$name.txt" "$cache/Godot-$name.txt"
  fi
done
printf 'b0435e3b3e4e55238f05f4b306f30524a1b2e20147810d436eaa554fa6855c80  %s/Godot-LICENSE.txt\n' "$cache" | sha256sum -c --status
printf 'cb1980c88089573bcacd7221d777c689bb8bbd778799f24c27fca0fe5f774d6d  %s/Godot-COPYRIGHT.txt\n' "$cache" | sha256sum -c --status
printf '%s\n' "$godot"
