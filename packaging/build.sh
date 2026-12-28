#!/usr/bin/env bash
# rpm と srpm をコンテナでビルドし、dist/ に出力する。podman が要る。
#   packaging/build.sh [Fedora のバージョン]
# mock を使うときは、出力された srpm を渡す: mock -r fedora-44-x86_64 dist/mushin-*.src.rpm
set -euo pipefail
cd "$(dirname "$0")/.."

if git submodule status --recursive | grep '^-' >&2; then
  echo 'サブモジュールが初期化されていません: git submodule update --init --recursive' >&2
  exit 1
fi

name="mushin-$(sed -n 's/^version = "\(.*\)"$/\1/p' moon.mod)"
rm -rf dist
mkdir dist
git ls-files -z --recurse-submodules -- ':!e2e' |
  tar --create --gzip --null --files-from=- --transform="s|^|$name/|" --file="dist/$name.tar.gz"

podman build --file packaging/Containerfile --build-arg FEDORA="${1:-44}" --output dist .
find dist -name '*.rpm'
