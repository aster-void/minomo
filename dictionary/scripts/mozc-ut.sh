#!/usr/bin/env bash
# Mozc-UT の辞書 (mozcdic-ut-*.txt.bz2) から、取り込む語の「読み<TAB>表記」を標準出力に書く。flake.nix と rpm の両方から使う。
#   dictionary/scripts/mozc-ut.sh <edict2> <place-names> <sudachidict> <neologd>
# jawiki は使わない。sudachidict と neologd に無い 47 万組は、ほとんどが作品名や施設名などの長い題名。
set -euo pipefail
export LC_ALL=C

words() {
  bzip2 -dc "$1" | cut -f 1,5
}

# 地名の括弧は、`西新宿新宿三井ビル(44階)` のような注記。
# neologd の数字で始まる語と時刻は、ほとんどが `45分`・`午後2時` のような数量で、漢数字の変換 (`午後二時`) に割り込む。
sort -u <(words "$1") <(words "$2" | grep -v '(') <(words "$3") <(words "$4" | grep -vE $'\t(午前|午後)?[0-9]')
