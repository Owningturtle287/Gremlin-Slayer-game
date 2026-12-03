#!/usr/bin/env bash
set -euo pipefail

version="${GODOT_VERSION:-4.6.3}"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
template_root="${XDG_DATA_HOME:-$HOME/.local/share}/godot/export_templates/${version}.stable"
release="https://github.com/godotengine/godot-builds/releases/download/${version}-stable"
name="Godot_v${version}-stable"
mkdir -p "$template_root" "${GODOT_BIN_DIRECTORY:-$HOME/.local/bin}"

curl --fail --location --retry 3 --silent --show-error "$release/${name}_linux.x86_64.zip" --output "$work/editor.zip"
unzip -qo "$work/editor.zip" -d "$work"
install -m 755 "$work/${name}_linux.x86_64" "$work/godot"
install -m 755 "$work/godot" "${GODOT_BIN_DIRECTORY:-$HOME/.local/bin}/godot"

curl --fail --location --retry 3 --silent --show-error "$release/${name}_export_templates.tpz" --output "$work/templates.tpz"
for template in "$@"; do
  unzip -p "$work/templates.tpz" "templates/$template" > "$template_root/$template"
done

if [[ -n "${GITHUB_PATH:-}" ]]; then
  printf '%s\n' "${GODOT_BIN_DIRECTORY:-$HOME/.local/bin}" >> "$GITHUB_PATH"
fi
