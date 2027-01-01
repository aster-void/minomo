#!/usr/bin/env bash
# 隔離した ibus-daemon と fcitx5 に D-Bus で打鍵し、確定した文字列を期待値と比べる。1 文字ずつの表示の安定性も確かめる。コンテナと画面は使わない。
set -euo pipefail
cd "$(dirname "$0")/.."

# 打鍵 (書式は ./dev.sh --help) と期待値の組。Minomo が処理しなかったキーは、確定した文字列の中にそのまま現れる
cases=(
  'korehapendesu' 'これはペンです'
  $'API\tkana' ' かな'                                    # 左文脈
  $'API\tkana' ' かな'                                    # ibus-daemon は、前回と同じ左文脈を送らない
  $'API\t<FocusOut>kana' ' かな'
  'API<C-m>kana' 'API かな'                               # 左文脈を知らせないアプリ
  $'fix<Cursor>s\te' 'e'                                  # 英単語の途中に打った文字は変換しない
  $'fix<Cursor>\te' ' え'
  $'GitHub<Cursor>を使う\tno' ' の'
  $'Andr\toid' 'oid'                                      # 左文脈の英単語の続き
  $'Git\thubwotukau' 'hub を使う'
  $'Git\twotukau' ' を使う'
  $'I told \tme , ' 'me , '                               # 英語の文の続き
  $'He told \tme  <Down>' '目'                            # 英語の文の後でも、日本語を候補にする
  $'printer \tno ' 'の'
  $'I told \tme' 'me'
  $'I told \tme,' 'me,'
  $'API😀\tkana' 'かな'                                   # カーソルの位置が、左文脈の文字数を超える
  'kyouha <Left>a' '今日は<Left>あ'                       # 確定してからキーをアプリに渡す
  'kyouha<C-a>' '今日は<C-a>'
  'kyouha<FocusOut>korehapendesu' '今日はこれはペンです'
  'kyouha<BS><BS><BS>a' 'あ'                             # かな 1 つずつ削除する
  'nihonngoha<BS><BS>jinn' '日本人'
  'src/app.tswohiraku' 'src/app.ts を開く'
  'kyou/asita  ' '今日/明日'                             # 選ばなかった `/` の表記も、候補の上位に残す
  'origin/main  <Down>' 'origin・main'
  'main.go  <Down>' 'main。ご'                            # 選ばなかった `.` の解釈
  'GitHub.' 'GitHub。'
  'kyouu<BS>' '今日'
  'kyouhagoogle<BS><BS>le' '今日は Google'
  'nihongo<Esc>abc<Henkan>' '日本語<Esc>abc'
  'kyouu<C-h>' '今日'
  '<C-h>kyou<C-m><C-m>' '<C-h>今日<C-m>'                   # 未確定文字列が無ければアプリに渡す
  'nihongo<C-[>abc<Henkan>' '日本語<C-[>abc'
  'korehapendesu<Muhenkan>abc<Henkan>kana' 'これはペンですabc かな'                # 無効の間にアプリに渡した文字も左文脈
  'nihongo<S-Esc>abc<Henkan>' '日本語<S-Esc>abc'
  'kana<Zenkaku_Hankaku>abc<Zenkaku_Hankaku>kana' 'かなabc かな'
  'korehapendesu<F7>' 'コレハペンデス'
  'a <Down><Down><Up>' '亜'                              # あ・亜・ア・在・有・a・飾り文字から選ぶ
  'ka <Up>' 'ka'
  'a<Down>' 'あ<Down>'
  'puzzledesu<F9>' 'puzzle です'
  'korehapendesu<F9>' 'これはぺんです'
  '<F7>a' '<F7>あ'
  './srcwohiraku' './src を開く'
  'I<S-Space>have a pen.' 'I have a pen.'                 # 英単語だけの打鍵は変換しない
  'make<S-Space>it<BS><BS><BS>' '負け'
  'claude<S-Space>code wotukau <Down>' 'Claude code を使う'      # 英単語の後の Space は空白、ほかの後は変換
  'googlewotukau <S-Space>it works' 'Google を使う it works'
  'printer cable' 'printer cable'
  'claudecode wotukau' 'Claude Code を使う'
  'github actions<BS><BS>nswotukau' 'GitHub Actions を使う'
  'I have a pen.' 'I have a pen.'
  'korehaprinter wotukau' 'これは printer を使う'
  'um dont ' 'um dont '                                   # 打ち終えた英単語は、末尾を打ちかけのローマ字とみなさない
  'made-up story' 'made-up story'
  'there is' 'there is'
  'make it' '負け IT'                                     # 日本語として表示している綴りの後は変換
  'printer  a' 'printer あ'                               # 空白の後の Space は、空白を除いて変換
  'printer  <BS> cable' 'printer cable'
  'Hi, kyouha' 'Hi, 今日は'                               # 英単語と区切りの記号の後の Space は空白
  'Hi,  ' 'Hi、'
  'Thanks! No, kyouha' 'Thanks! No, 今日は'
  'korehaReact, Vuewotukau' 'これは React, Vue を使う'
  'Node.js,React' 'Node.js、React'
  'no, ' 'の、'                                           # 日本語として表示している綴りの後は変換
  'um, ' 'うん、'
  'kyouha, ' '今日は、'
  'korehats, ' 'これは TS, '
  '<Burst>Hi, kyouha' 'Hi, 今日は'
  # 打鍵が速くてライブ変換が行われなくても、Space の動作は変わらない
  '<Burst>printer cable' 'printer cable'
  '<Burst>korehaprinter wotukau' 'これは printer を使う'
  '<Burst>make it' '負け IT'
  '<Burst>printer  a' 'printer あ'
  'yomodachinikarita' '友達に借りた'                      # 打ち間違い
  'cinisitemiru' 'CI にしてみる'
  'comattacoto...' '困ったこと...'
  'kyouha\neq<BS>' '今日は'                               # 記号 1 つずつ削除する
  'kyouha\neqha<BS>&ne;' '今日は≠≠'
  'か゛っこうへいく、' '学校へ行く、'                       # OS のかな配列の keysym
  'か゛っこう<F7>' 'ガッコウ'
  'か゛<BS>は゜んをたへ゛る' 'パンを食べる'
  'em-dash  <Up>' '—'                                     # 記号の名前。最後の候補
  'korehats' 'これはts'                                   # ライブ変換では、末尾を打っている途中とみなす
  'korehats ' 'これは TS'
  'puzzledesu' 'puzzle です'                              # 英単語の中の zl を → にしない
  # 候補の一覧
  $'a\t- <Candidates>' '[*-|‐ (ハイフン)|– (en dash、二分ダッシュ)|— (em dash、全角ダッシュ)|― (horizontal bar、水平線)|− (マイナス記号)|ー (長音記号)|〜 (波ダッシュ)|⁻ (上付きマイナス)]-'
  'typ  <Candidates>' '[typ|*type|typo]type'              # 打ちかけの英単語の補完
  'a  <Candidates>' '[あ|*亜|ア|在|有|a|🅰️|∀|⩜]亜'
  'a <Down><Candidates>' '[あ|*亜|ア|在|有|a|🅰️|∀|⩜]亜'
  'a <BS><Candidates>' '[]あ'
  'a <FocusOut><Candidates>' 'あ[]'
  'a <Click><Candidates>' '[あ|*亜|ア|在|有|a|🅰️|∀|⩜]亜'
  # 1 ページは 9 個
  $'a\t- <Up><Candidates>' '[*₋ (下付き文字 subscript minus)]₋'
  $'a\t- <Up><Up><Candidates>' '[-|‐ (ハイフン)|– (en dash、二分ダッシュ)|— (em dash、全角ダッシュ)|― (horizontal bar、水平線)|− (マイナス記号)|ー (長音記号)|〜 (波ダッシュ)|*⁻ (上付きマイナス)]⁻'
  $'a\t[ <Up><Click><Candidates>' '[｛ (全角波括弧 (始め))|*〚 (始め二重角括弧)|〘 (始め二重亀甲括弧)|〝 (始めダブルミニュート)|‹ (単一山形引用符 single left-pointing angle quotation mark)|« (左山括弧)]〚'
  $'a\t- <NextPage><Down>' '‐'                            # ページを送っても、選択中の候補は変わらない
  # 予測
  'tanosii\bigcu<Candidates>' '[楽しい⋃ (\bigcup)|楽しい⨃ (\bigcupdot)]楽しい\bigcu'
  'tanosii\bigcu<Tab><Candidates>' '[*楽しい⋃ (\bigcup)|楽しい⨃ (\bigcupdot)|tanosii\bigcu]楽しい⋃'
  '\bigcu <Down><Candidates>' '[⋃ (\bigcup)|*⨃ (\bigcupdot)|\bigcu]⨃'
  '\bigcu<Up><BS><Candidates>' '[⋃ (\bigcup)|⨃ (\bigcupdot)]\bigcu'
  '\bigcu<Click><Candidates>' '[⋃ (\bigcup)|*⨃ (\bigcupdot)|\bigcu]⨃'
  'tanosii\sax<Tab><Candidates>' '[*楽しい🎷 (\saxophone)|tanosii\sax]楽しい🎷'
  '\sax' '\sax'                                           # 予測を選ばなければ、表示のまま確定する
  'sakkusu <Down><Down>' '🎷'                             # 絵文字の読み
  'a<Tab>' 'あ<Tab>'
  # 行頭の記号の後の Space は空白
  '- nihongo' '- 日本語'
  '1. nihongo' '1. 日本語'
  'kyou- nihongo' '今日ー日本語'                           # 行頭でなければ変換
  # スラッシュコマンドは、アプリに渡す
  '/commit' '/commit'
  '/commit-x:y/z.w' '/commit-x:y/z.w'
  '/commit nihongo' '/commit 日本語'
  '/comi<BS>mit' '/comi<BS>mit'
  'kyou/commit' '今日・commit'
  '/commit<C-m>/' '/commit<C-m>/'                         # 左文脈を知らせないアプリ
)

# check <名前> <ケースの配列の名前> [dev.sh の引数]
check() {
  local -n selected=$2
  local input='' expected='' actual i
  for ((i = 0; i < ${#selected[@]}; i += 2)); do
    input+=${selected[i]}$'\n'
    expected+="${selected[i]} => ${selected[i + 1]}"$'\n'
  done
  if ! actual=$(./dev.sh --type-chars "${@:3}" <<<"${input%$'\n'}"); then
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

# 拡張子か TLD の付いた名前と、その後ろの打鍵
names=(
  src/app.ts wohiraku
  docs/README.md woyomu
  app.TS wohiraku
  app.ts nihakaku
  example.com wohiraku
  github.io wohiraku
  index.json wohiraku
  main.py wohiraku
  main.go wohiraku
  main.java wotukau
  index.html nonakami
)

# 1 文字ずつ打つ間、名前の `.` の次の文字からの表示が、名前で始まるか
check_names() {
  local i j name stem typed text input='' status=0
  for ((i = 0; i < ${#names[@]}; i += 2)); do
    name=${names[i]} typed=${names[i]}${names[i + 1]} stem=${names[i]%.*}
    for ((j = ${#stem} + 2; j <= ${#typed}; j++)); do
      input+="$name"$'\t'"${typed:0:j}"$'\n'
    done
  done
  while IFS=$'\t' read -r name typed text; do
    if [[ $text != "${typed:0:${#name}}"* ]]; then
      echo "- $typed => $text"
      status=1
    fi
  done < <(paste <(printf %s "$input") <(cut -f2 <<<"${input%$'\n'}" | ./dev.sh --convert))
  if [ "$status" = 0 ]; then echo "ok   1 文字ずつの表示"; else echo "FAIL 1 文字ずつの表示"; fi
  return "$status"
}

check ibus cases &
ibus=$!
status=0
check fcitx5 cases --fcitx5 || status=1
wait "$ibus" || status=1
check_names || status=1
exit "$status"
