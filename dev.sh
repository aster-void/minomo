#!/usr/bin/env bash
# 開発用コマンド (src/cmd/dev) をビルドして実行する。使い方は ./dev.sh --help
set -euo pipefail
cd "$(dirname "$0")"
if [ -z "${MINOMO_MODEL:-}" ]; then
  exec nix develop -c ./dev.sh "$@"
fi
PATH=$PATH:$HOME/.moon/bin moon build -q --release --target native src/cmd/minomo src/cmd/dev src/cmd/build_dictionary >/dev/null
bin=$PWD/_build/native/release/build/aster-void/minomo/cmd
sources=("$MINOMO_MOZC" "$MINOMO_MOZC_UT" "$MINOMO_SCOWL" "$MINOMO_NAMES" "$MINOMO_E2K" dictionary "$MINOMO_MELTYPE"/*.txt)
# 辞書を作るのに 5 秒かかるので、材料が同じなら作り直さない。/nix/store の材料は、パスが内容ごとに違う
key=$( (echo "${sources[@]}"; find dictionary "$bin/build_dictionary/build_dictionary.exe" -type f -exec sha256sum {} + | sort) | sha256sum | cut -c1-16)
export MINOMO_DICTIONARY=$PWD/_build/dictionary-$key
if [ ! -e "$MINOMO_DICTIONARY" ]; then
  # 並列に実行した dev.sh が、書きかけの辞書を読まないようにする
  dictionary=$(mktemp _build/dictionary.XXXXXX)
  "$bin/build_dictionary/build_dictionary.exe" "${sources[@]:0:6}" "$dictionary" "${sources[@]:6}"
  mv "$dictionary" "$MINOMO_DICTIONARY"
  find _build -maxdepth 1 -name 'dictionary-*' ! -name "dictionary-$key" -delete
fi
if [[ " $* " != *" --type-chars "* ]]; then
  exec "$bin/dev/dev.exe" "$@"
fi

# ビルドした Minomo だけを登録した、隔離した ibus-daemon か fcitx5 の上で実行する
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export HOME=$tmp XDG_RUNTIME_DIR=$tmp XDG_CONFIG_HOME=$tmp/config XDG_CACHE_HOME=$tmp/cache XDG_DATA_HOME=$tmp/data
unset DISPLAY WAYLAND_DISPLAY IBUS_ADDRESS
if [[ " $* " = *" --fcitx5 "* ]]; then
  cmake -S src/fcitx5 -B _build/fcitx5 -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_LIBDIR=lib -DCMAKE_INSTALL_DATADIR=data >/dev/null
  cmake --build _build/fcitx5 >/dev/null
  cmake --install _build/fcitx5 --prefix "$tmp" >/dev/null
  FCITX_ADDON_DIRS=$tmp/lib/fcitx5:$(dirname "$(dirname "$(command -v fcitx5)")")/lib/fcitx5
  export FCITX_ADDON_DIRS
  mkdir -p "$tmp/data/dbus-1/services" "$tmp/config/fcitx5"
  cat > "$tmp/data/dbus-1/services/minomo.service" <<EOS
[D-BUS Service]
Name=io.github.aster_void.Minomo1
Exec=$bin/minomo/minomo.exe
EOS
  cat > "$tmp/config/fcitx5/profile" <<EOS
[Groups/0]
Name=Default
Default Layout=us
DefaultIM=minomo

[Groups/0/Items/0]
Name=minomo

[GroupOrder]
0=Default
EOS
  start='
    fcitx5 --verbose "*=2" --disable=all --enable=dbus,dbusfrontend,keyboard,minomo &
    trap "fcitx5-remote -e; wait" EXIT
    until fcitx5-remote >/dev/null 2>&1; do sleep 0.1; done'
else
  export IBUS_COMPONENT_PATH=$tmp/component
  mkdir "$tmp/component"
  cat > "$tmp/engine" <<EOS
#!/bin/sh
IBUS_ADDRESS="\$(ibus address)" exec "$bin/minomo/minomo.exe" --ibus
EOS
  chmod +x "$tmp/engine"
  sed "s|@PREFIX@/libexec/minomo/ibus-engine-minomo|$tmp/engine|; s|@VERSION@|0|" packaging/assets/minomo.xml > "$tmp/component/minomo.xml"
  start='
    ibus-daemon --panel=disable --config=disable --daemonize
    until ibus address 2>/dev/null | grep -q unix; do sleep 0.1; done
    IBUS_ADDRESS=$(ibus address)
    export IBUS_ADDRESS'
fi
# 省略時に nix の dbus が読む /etc/dbus-1/session.conf は、NixOS 以外では空のことがある
dbus_conf=$(dirname "$(dirname "$(command -v dbus-run-session)")")/share/dbus-1/session.conf
# dbus-daemon のログだけを捨てる
dbus-run-session --config-file="$dbus_conf" -- bash -c "set -e; exec 2>&3; $start"'
  "$@"' _ "$bin/dev/dev.exe" "$@" 3>&2 2>/dev/null
