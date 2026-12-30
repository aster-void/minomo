#!/usr/bin/env bash
# ビルドして $DESTDIR<prefix> に配置する。libllama と環境変数 MINOMO_MODEL (モデルのパス)・MINOMO_MOZC (Mozc の src/data/dictionary_oss)・MINOMO_MELTYPE (Meltype の dictionaries/words)・MINOMO_MOZC_UT (dictionary/scripts/mozc-ut.sh の出力)・MINOMO_SCOWL (dictionary/scripts/scowl.sh の出力)・MINOMO_NAMES (dictionary/scripts/names.sh の出力)・MINOMO_E2K (e2k の katakana_dict.jsonl) が要る。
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
moon run --release --target native src/cmd/build_dictionary -- "$MINOMO_MOZC" "$MINOMO_MOZC_UT" "$MINOMO_SCOWL" "$MINOMO_NAMES" "$MINOMO_E2K" dictionary "$root/share/minomo/dictionary" "$MINOMO_MELTYPE"/*.txt
