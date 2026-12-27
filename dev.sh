#!/usr/bin/env bash
# 開発用コマンド (cmd/dev) をビルドして実行する。使い方は ./dev.sh --help
set -euo pipefail
cd "$(dirname "$0")"
if [ -z "${MUSHIN_MODEL:-}" ]; then
  exec nix develop -c ./dev.sh "$@"
fi
PATH=$PATH:$HOME/.moon/bin moon build -q --release --target native cmd/mushin cmd/dev >/dev/null
bin=$PWD/_build/native/release/build/aster-void/mushin/cmd
if [ "${1:-}" != --type-chars ]; then
  exec "$bin/dev/dev.exe" "$@"
fi

# ビルドした mushin だけを登録した、隔離した ibus-daemon の上で実行する
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export HOME=$tmp XDG_RUNTIME_DIR=$tmp XDG_CONFIG_HOME=$tmp/config XDG_CACHE_HOME=$tmp/cache IBUS_COMPONENT_PATH=$tmp/component
unset DISPLAY WAYLAND_DISPLAY IBUS_ADDRESS
mkdir "$tmp/component"
cat > "$tmp/engine" <<EOS
#!/bin/sh
IBUS_ADDRESS="\$(ibus address)" exec "$bin/mushin/mushin.exe"
EOS
chmod +x "$tmp/engine"
sed "s|@PREFIX@/libexec/mushin/ibus-engine-mushin|$tmp/engine|; s|@VERSION@|0|" data/mushin.xml > "$tmp/component/mushin.xml"
# dbus-daemon のログだけを捨てる
dbus-run-session -- bash -c '
  set -e
  exec 2>&3
  ibus-daemon --panel=disable --config=disable --daemonize
  until ibus address 2>/dev/null | grep -q unix; do sleep 0.1; done
  IBUS_ADDRESS=$(ibus address) "$@"' _ "$bin/dev/dev.exe" "$@" 3>&2 2>/dev/null
