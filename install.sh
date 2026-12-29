#!/usr/bin/env bash
# ビルドして $DESTDIR<prefix> に配置する。libllama と環境変数 MUSHIN_MODEL (モデルのパス)・MUSHIN_MOZC (Mozc の src/data/dictionary_oss)・MUSHIN_MELTYPE (Meltype の dictionaries/words)・MUSHIN_MOZC_UT (data/mozc-ut.sh の出力)・MUSHIN_SCOWL (data/scowl.sh の出力) が要る。
set -euo pipefail
prefix=$(realpath -m "${1:?usage: [DESTDIR=<dir>] install.sh <prefix>}")
root="${DESTDIR:-}$prefix"
cd "$(dirname "$0")"
version=$(sed -n 's/^version = "\(.*\)"$/\1/p' moon.mod)

expand() {
  sed "s|@PREFIX@|$prefix|g; s|@VERSION@|$version|g" "$1"
}

moon install --bin "$root/libexec/mushin" ./src/cmd/mushin
expand data/ibus-engine-mushin | install -Dm755 /dev/stdin "$root/libexec/mushin/ibus-engine-mushin"
expand data/mushin.service | install -Dm644 /dev/stdin "$root/share/dbus-1/services/io.github.aster_void.Mushin1.service"
expand data/mushin.xml | install -Dm644 /dev/stdin "$root/share/ibus/component/mushin.xml"
install -Dm644 "$MUSHIN_MODEL" "$root/share/mushin/zenz.gguf"
moon run --release --target native src/cmd/build_dictionary -- "$MUSHIN_MOZC" "$MUSHIN_MOZC_UT" "$MUSHIN_SCOWL" data "$root/share/mushin/dictionary" "$MUSHIN_MELTYPE"/*.txt
