#!/usr/bin/env bash
# アプリに打鍵し、アプリが受け取った文字列を期待値と比べる。session.sh が実行する。
set -euo pipefail

case $DISPLAY_SERVER in
  x11)
    focused() { xdotool getactivewindow getwindowname 2>/dev/null; }
    type_text() { xdotool type --delay 30 "$1"; }
    key() { xdotool key "$1"; }
    type_key_type() { type_text "$1"; key "$2"; type_text "$3"; }
    screenshot() { import -window root "$1"; }
    ;;
  wayland)
    focused() { swaymsg -t get_tree | jq -r '.. | objects | select(.focused == true).name'; }
    type_text() { wtype -d 30 "$1"; }
    key() { wtype -k "$1"; }
    # wtype は起動のたびにキーマップを替える。IME がアプリに渡したキーは、届くのが次の起動より遅れると、別のキーになる
    type_key_type() { wtype -d 30 "$1" -k "$2" "$3"; }
    screenshot() { grim "$1"; }
    ;;
esac
case $FRAMEWORK in
  fcitx5)
    select_() { fcitx5-remote -s "$1"; }
    selected() { fcitx5-remote -n; }
    direct=keyboard-us
    ;;
  ibus)
    # layout が default のエンジンでは、切り替えに成功しても 1 で終了する
    select_() { ibus engine "$1" || true; }
    selected() { ibus engine; }
    direct=xkb:us::eng
    ;;
esac

# until_ <期待値> <コマンド>: コマンドの出力が期待値になるまで待つ
until_() {
  for ((i = 0; i < 100; i++)); do
    if [ "$("$2")" = "$1" ]; then return; fi
    sleep 0.1
  done
  echo "$2 が $1 にならない"
  exit 1
}
use() {
  select_ "$1"
  until_ "$1" selected
}
# ライブ変換の表示と、アプリのフレームワークへの接続は、外から完了を検出できない
settle() { sleep 0.5; }

entry() { exec zenity --entry --title="$1" --text=""; }
terminal() { xterm -title "$1" -e bash -c 'read -r line; echo "$line" >/tmp/line' && cat /tmp/line; }

failed=0
# case_ <名前> <アプリ> <期待値> <操作>
# 操作の後の Return で未確定文字列を確定し、次の Return でアプリに文字列を出力させる
case_() {
  "$2" e2e >/tmp/actual 2>/dev/null &
  local app=$! actual
  until_ e2e focused
  settle
  use minomo
  "$4"
  settle
  screenshot "/out/$FRAMEWORK-$DISPLAY_SERVER-$4.png"
  key Return
  key Return
  timeout 5 tail --pid="$app" -f /dev/null || kill "$app"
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
  settle
  type_text hasi
}
pass_key() { type_key_type "kyouha " Left a; }
switch_input_method() {
  type_text korehapendesu
  settle
  use "$direct"
  type_text abc
  use minomo
}
ime_switch() {
  type_text korehapendesu
  key Muhenkan
  type_text abc
  key Henkan
  type_text korehapendesu
}
move_focus() {
  type_text kyouha
  settle
  zenity --entry --title=other --text="" >/dev/null 2>&1 &
  local other=$!
  until_ other focused
  kill "$other"
  until_ e2e focused
  settle
  use minomo
  # 「今日は」が確定していれば、その後に続く
  type_text korehapendesu
}

case_ "ライブ変換" entry "これはペンです" live
case_ "左文脈" entry "川にかかる橋" left_context
case_ "変換後のキーをアプリに渡す順序" entry "今日あは" pass_key
case_ "入力メソッドを切り替えると確定する" entry "これはペンですabc" switch_input_method
case_ "無変換で確定して直接入力にし、変換で戻す" entry "これはペンですabc これはペンです" ime_switch
if [ "$DISPLAY_SERVER" = x11 ]; then
  # Wayland では、フォーカスが外れた後の確定を sway が受け取らず、未確定文字列が消える (fcitx5-anthy も同じ)
  case_ "フォーカスが外れると確定する" entry "今日はこれはペンです" move_focus
  xim() { type_text korehapendesu; }
  case_ "XIM" terminal "これはペンです" xim
fi
exit "$failed"
