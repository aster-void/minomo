#!/usr/bin/env bash
# rpm をビルドしてコンテナに入れ、仮想の画面で GUI アプリに打鍵する。podman が要る。
#   e2e/run.sh [Fedora のバージョン]
# スクリーンショットを dist/e2e/ に出力する。
set -euo pipefail
cd "$(dirname "$0")/.."
fedora=${1:-44}

packaging/build.sh "$fedora"
image=$(podman build --quiet --file e2e/fedora/Containerfile --build-arg FEDORA="$fedora" .)
mkdir dist/e2e

status=0
for target in "fcitx5 x11" "fcitx5 wayland" "ibus x11"; do
  echo "== $target"
  # label=disable: SELinux が、マウントしたディレクトリの読み書きを拒否する
  # shellcheck disable=SC2086
  podman run --rm --network=none --security-opt label=disable --volume "$PWD/e2e:/e2e:ro" --volume "$PWD/dist/e2e:/out" \
    "$image" /e2e/session.sh $target || status=1
done
exit "$status"
