#!/usr/bin/env bash
# SCOWL (scowl-*.tar.gz) から、取り込む英単語を 1 行 1 語で標準出力に書く。flake.nix と rpm の両方から使う。
#   dictionary/scripts/scowl.sh <scowl-*.tar.gz>
# ファイル名の数字は珍しさで、大きいほど珍しい。3 文字以下の語は、略語や接辞が多いので、よく使う語だけにする。
set -euo pipefail
export LC_ALL=C

{
  tar -xzOf "$1" --wildcards \
    '*/final/english-words.[1-6]*' '*/final/american-words.[1-6]*' '*/final/british-words.[1-6]*' |
    grep -xE '[a-z]{4,}'
  tar -xzOf "$1" --wildcards '*/final/english-words.[12]0' | grep -xE '[a-z]{1,3}'
} | sort -u
