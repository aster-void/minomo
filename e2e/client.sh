#!/usr/bin/env bash
# 隔離した ibus-daemon と fcitx5 に D-Bus で打鍵し、確定した文字列を期待値と比べる。コンテナと画面は使わない。
set -euo pipefail
cd "$(dirname "$0")/.."

# 打鍵 (書式は ./dev.sh --help) と期待値の組。mushin が処理しなかったキーは、確定した文字列の中にそのまま現れる
cases=(
  'korehapendesu' 'これはペンです'
  $'API\tkana' ' かな'                                    # 左文脈
  'kyouha <Left>a' '今日は<Left>あ'                       # 確定してからキーをアプリに渡す
  'kyouha<C-a>' '今日は<C-a>'
  'kyouha<FocusOut>korehapendesu' '今日はこれはペンです'
  'kyouu<BS>' '今日'
  'nihongo<Esc>abc<Henkan>' '日本語<Esc>abc'
  'korehapendesu<Muhenkan>abc<Henkan>kana' 'これはペンですabcかな'
  'korehapendesu<F7>' 'コレハペンデス'
  '<F7>a' '<F7>あ'
  'puzzledesu' 'puzzle です'                              # 英単語の中の zl を → にしない
)
input='' expected=''
for ((i = 0; i < ${#cases[@]}; i += 2)); do
  input+=${cases[i]}$'\n'
  expected+="${cases[i]} => ${cases[i + 1]}"$'\n'
done

# check <名前> [dev.sh の引数]
check() {
  local actual
  if ! actual=$(./dev.sh --type-chars "${@:2}" <<<"${input%$'\n'}"); then
    echo "FAIL $1: dev.sh が失敗した"
    return 1
  fi
  if diff -u --label 期待値 --label "$1" <(printf %s "$expected") <(paste -d '\n' <(printf %s "$input") <(printf '%s\n' "$actual") | sed 'N; s/\n/ => /'); then
    echo "ok   $1"
  else
    echo "FAIL $1"
    return 1
  fi
}

check ibus &
ibus=$!
status=0
check fcitx5 --fcitx5 || status=1
wait "$ibus" || status=1
exit "$status"
