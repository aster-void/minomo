#!/usr/bin/env bash
# Mozc-UT の辞書 (mozcdic-ut-*.txt.bz2) から、取り込む語の「読み<TAB>表記」を標準出力に書く。flake.nix と rpm の両方から使う。
#   dictionary/scripts/mozc-ut.sh <edict2> <place-names> <sudachidict> <neologd> <jawiki>
# sudachidict・neologd・jawiki は合わせて 200 万組を超え、ほとんどが珍しい固有名詞なので、3 つすべてではなく 2 つ以上にある語を使う。
# 1 つだけにある語は、誤読や表記揺れも多くなる。
set -euo pipefail
export LC_ALL=C

words() {
  bzip2 -dc "$1" | cut -f 1,5 | sort -u
}

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
words "$3" > "$tmp/sudachidict"
words "$4" > "$tmp/neologd"
words "$5" > "$tmp/jawiki"
comm -12 "$tmp/sudachidict" "$tmp/neologd" > "$tmp/sn"
comm -12 "$tmp/sudachidict" "$tmp/jawiki" > "$tmp/sw"
comm -12 "$tmp/neologd" "$tmp/jawiki" > "$tmp/nw"

# 地名の括弧は、`西新宿新宿三井ビル(44階)` のような注記
sort -u <(words "$1") <(words "$2" | grep -v '(') "$tmp/sn" "$tmp/sw" "$tmp/nw"
