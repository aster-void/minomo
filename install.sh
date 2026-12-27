#!/usr/bin/env bash
# ビルドして <prefix> に配置する。`nix develop` の中で実行する。
# <prefix>/share/ibus/component は IBUS_COMPONENT_PATH に含める。
set -euo pipefail
prefix=$(realpath -m "${1:?usage: install.sh <prefix>}")
cd "$(dirname "$0")"

moon install --bin "$prefix/libexec" ./cmd/mushin
install -Dm644 "$MUSHIN_MODEL" "$prefix/share/mushin/zenz.gguf"
install -Dm755 /dev/stdin "$prefix/libexec/ibus-engine-mushin" <<EOF
#!/bin/sh
IBUS_ADDRESS="\$(ibus address)" MUSHIN_MODEL="$prefix/share/mushin/zenz.gguf" exec "$prefix/libexec/mushin"
EOF
mkdir -p "$prefix/share/ibus/component"
sed "s|@PREFIX@|$prefix|" data/mushin.xml > "$prefix/share/ibus/component/mushin.xml"
