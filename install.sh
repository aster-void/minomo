#!/usr/bin/env bash
# ビルドして $DESTDIR<prefix> に配置する。libllama と環境変数 MINOMO_MODEL (モデルのパス)・MINOMO_SOURCES (dictionary/scripts/sources.sh の出力) が要る。
set -euo pipefail
prefix=$(realpath -m "${1:?usage: [DESTDIR=<dir>] install.sh <prefix>}")
root="${DESTDIR:-}$prefix"
cd "$(dirname "$0")"
version=$(sed -n 's/^version = "\(.*\)"$/\1/p' moon.mod)

expand() {
  sed "s|@PREFIX@|$prefix|g; s|@VERSION@|$version|g" "$1"
}

moon install --bin "$root/libexec/minomo" ./src/cmd/minomo
expand packaging/assets/ibus-engine-minomo | install -Dm755 /dev/stdin "$root/libexec/minomo/ibus-engine-minomo"
expand packaging/assets/minomo.service | install -Dm644 /dev/stdin "$root/share/dbus-1/services/io.github.aster_void.Minomo1.service"
expand packaging/assets/minomo.xml | install -Dm644 /dev/stdin "$root/share/ibus/component/minomo.xml"
install -Dm644 "$MINOMO_MODEL" "$root/share/minomo/zenz.gguf"
moon run --release --target native src/cmd/build_dictionary -- "$MINOMO_SOURCES" dictionary "$root/share/minomo/dictionary"
