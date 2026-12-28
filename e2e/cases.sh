#!/usr/bin/env bash
# アプリに打鍵し、アプリが受け取った文字列を期待値と比べる。session.sh が実行する。
set -euo pipefail

case $DISPLAY_SERVER in
  x11)
    window() { xdotool search --onlyvisible --name "^$1\$" >/dev/null 2>&1; }
    type_text() { xdotool type --delay 30 "$1"; }
    key() { xdotool key "$1"; }
    screenshot() { import -window root "$1"; }
    ;;
  wayland)
    window() { swaymsg -t get_tree | grep -q "\"name\": \"$1\""; }
    type_text() { wtype -d 30 "$1"; }
    key() { wtype -k "$1"; }
    screenshot() { grim "$1"; }
    ;;
esac
case $FRAMEWORK in
  fcitx5)
    on() { fcitx5-remote -s mushin; }
    off() { fcitx5-remote -s keyboard-us; }
    ;;
  ibus)
    # layout が default のエンジンでは、切り替えに成功しても 1 で終了する
    on() { ibus engine mushin || [ "$(ibus engine)" = mushin ]; }
    off() { ibus engine xkb:us::eng; }
    ;;
esac

wait_window() {
  for ((i = 0; i < 100; i++)); do
    if window "$1"; then
      sleep 1 # フォーカスが移るまで
      return
    fi
    sleep 0.1
  done
  echo "ウィンドウ $1 が開かない"
  exit 1
}

entry() { exec zenity --entry --title="$1" --text=""; }
terminal() { xterm -title "$1" -e bash -c 'read -r line; echo "$line" >/tmp/line' && cat /tmp/line; }

failed=0
# case_ <名前> <アプリ> <期待値> <操作>
# 操作の後の Return で未確定文字列を確定し、次の Return でアプリに文字列を出力させる
case_() {
  "$2" e2e >/tmp/actual 2>/dev/null &
  local app=$! actual
  wait_window e2e
  on
  sleep 0.5
  "$4"
  sleep 1
  screenshot "/out/$FRAMEWORK-$DISPLAY_SERVER-$4.png"
  key Return
  sleep 0.5
  key Return
  for ((i = 0; i < 30; i++)); do
    if ! kill -0 "$app" 2>/dev/null; then break; fi
    sleep 0.1
  done
  kill "$app" 2>/dev/null || true
  wait "$app" || true
  actual=$(cat /tmp/actual)
  if [ "$actual" = "$3" ]; then
    echo "ok   $1"
  else
    echo "FAIL $1: 期待値 [$3] 実際 [$actual]"
    failed=1
  fi
}

live() { type_text korehapendesu; }
left_context() {
  type_text kawanikakaru
  key Return
  sleep 0.5
  type_text hasi
}
pass_key() {
  type_text "kyouha "
  key Left
  type_text a
}
switch_input_method() {
  type_text korehapendesu
  sleep 0.5
  off
  sleep 0.5
  type_text abc
  on
}
move_focus() {
  type_text kyouha
  sleep 0.5
  zenity --entry --title=other --text="" >/dev/null 2>&1 &
  local other=$!
  wait_window other
  kill "$other"
  sleep 0.5
  # 確定済みなら、この打鍵の前に「今日は」が残っている
  on
  sleep 0.5
  type_text korehapendesu
}

case_ "ライブ変換" entry "これはペンです" live
case_ "左文脈" entry "川にかかる橋" left_context
case_ "変換後のキーをアプリに渡す順序" entry "今日あは" pass_key
case_ "入力メソッドを切り替えると確定する" entry "これはペンですabc" switch_input_method
if [ "$DISPLAY_SERVER" = x11 ]; then
  # Wayland では、フォーカスが外れた後の確定を sway が受け取らず、未確定文字列が消える (fcitx5-anthy も同じ)
  case_ "フォーカスが外れると確定する" entry "今日はこれはペンです" move_focus
  xim() { type_text korehapendesu; }
  case_ "XIM" terminal "これはペンです" xim
fi
exit "$failed"
