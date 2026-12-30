#!/usr/bin/env bash
# simple-icons (data/simple-icons.json) のブランド名と、nixpkgs (tar.gz) のパッケージ名のうち、1 語の名前を 1 行 1 語で標準出力に書く。flake.nix と rpm の両方から使う。
#   dictionary/scripts/names.sh <simple-icons.json> <nixpkgs.tar.gz>
# 大文字と小文字だけが違う名前は先の行を使うので、表記の正しい simple-icons を先に書く。
set -euo pipefail
export LC_ALL=C

grep -oP '^\t\t"title": "\K[A-Za-z][A-Za-z0-9-]{2,}(?=",$)' "$1"
tar -tzf "$2" | grep -oP '^[^/]+/pkgs/by-name/../\K[a-z]{3,}(?=/package\.nix$)'
