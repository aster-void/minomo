#!/usr/bin/env bash
# simple-icons (data/simple-icons.json) のブランド名と、nixpkgs (tar.gz) のパッケージ名を 1 行に 1 つずつ標準出力に書く。空白を含むのは simple-icons の名前だけ。flake.nix と rpm の両方から使う。
#   dictionary/scripts/names.sh <simple-icons.json> <nixpkgs.tar.gz>
# 大文字と小文字だけが違う名前は先の行を使うので、表記の正しい simple-icons を先に書く。
set -euo pipefail
export LC_ALL=C

grep -oP '^\t\t"title": "\K[A-Za-z][A-Za-z0-9-]{2,}(?=",$)' "$1"
grep -oP "^\t\t\"title\": \"\K[A-Za-z][A-Za-z0-9.'-]*( [A-Za-z0-9.'-]+)+(?=\",\$)" "$1"
tar -tzf "$2" | grep -oP '^[^/]+/pkgs/by-name/../\K[a-z]{3,}(?=/package\.nix$)'
