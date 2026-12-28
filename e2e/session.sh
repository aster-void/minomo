#!/usr/bin/env bash
# コンテナの中で、仮想の画面とフレームワークを起動して cases.sh を実行する。
#   session.sh <fcitx5|ibus> <x11|wayland>
set -euo pipefail
export FRAMEWORK=$1 DISPLAY_SERVER=$2
export LANG=C.UTF-8 NO_AT_BRIDGE=1 GSK_RENDERER=cairo
export XDG_RUNTIME_DIR=/tmp/runtime
mkdir -m700 "$XDG_RUNTIME_DIR"
mkdir -p ~/.config/fcitx5
cat > ~/.config/fcitx5/profile <<EOS
[Groups/0]
Name=Default
Default Layout=us
DefaultIM=mushin

[Groups/0/Items/0]
Name=keyboard-us

[Groups/0/Items/1]
Name=mushin

[GroupOrder]
0=Default
EOS

case $FRAMEWORK in
  fcitx5) im=fcitx start="fcitx5 -d" ;;
  ibus) im=ibus start="ibus-daemon --xim --daemonize" ;;
esac
case $DISPLAY_SERVER in
  x11)
    export DISPLAY=:9 GDK_BACKEND=x11 GTK_IM_MODULE=$im XMODIFIERS=@im=$im
    Xvfb "$DISPLAY" -screen 0 700x300x24 >/tmp/display.log 2>&1 &
    until xdotool getdisplaygeometry >/dev/null 2>&1; do sleep 0.1; done
    desktop=(openbox --startup)
    ;;
  wayland)
    export WLR_BACKENDS=headless WLR_LIBINPUT_NO_DEVICES=1 WLR_RENDERER=pixman
    export GDK_BACKEND=wayland GTK_IM_MODULE=wayland
    cat > /tmp/sway <<EOS
output HEADLESS-1 resolution 700x300
xwayland disable
exec bash /tmp/desktop.sh
EOS
    desktop=(sway --config /tmp/sway)
    ;;
esac
# デスクトップの中で実行し、終了コードをファイルで受け取る
cat > /tmp/desktop.sh <<EOS
$start >/tmp/framework.log 2>&1
/e2e/cases.sh >/tmp/result 2>&1
echo \$? >/tmp/status
EOS
if [ "$DISPLAY_SERVER" = x11 ]; then
  desktop+=("bash /tmp/desktop.sh")
fi
dbus-run-session -- "${desktop[@]}" >/tmp/desktop.log 2>&1 &
for ((i = 0; i < 1200; i++)); do
  if [ -s /tmp/status ]; then break; fi
  sleep 0.1
done
if [ -e /tmp/result ]; then cat /tmp/result; fi
if [ "$(cat /tmp/status 2>/dev/null)" != 0 ]; then
  tail -n 20 /tmp/desktop.log /tmp/framework.log || true
  exit 1
fi
