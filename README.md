# Minomo

IBus・fcitx5 用のミニマルな日本語入力です。
[Mozc](https://github.com/google/mozc)・[Meltype](https://github.com/meltype/Meltype)・[Mozc-UT](https://github.com/utuhiro78/merge-ut-dictionaries) の辞書と英単語の一覧で変換の候補を作り、[zenz](https://huggingface.co/Miwa-Keita/zenz-v3.2-small-gguf) で選びます (`githubdepushsuru` → GitHub で push する)。
学習・ユーザー辞書はありません。

| 状態 | キー | 動作 |
|---|---|---|
| 入力中 | 文字 | ライブ変換 |
| 入力中 | 日本語の後の Space | 変換 (続けて押すと、ほかの候補・ひらがな・打鍵のままの順に切り替わる)。記号は、読みや英語名でも候補に出る (`mugendai` → ∞、`em-dash` → —。英語名では Space を 2 回押す)。絵文字は、入力全体が読みかその一部なら候補に出る (`sakkusu` → 🎷) |
| 入力中 | 英単語の後の Space | 空白を入力する (`printer cable`)。かなとしても読める綴りは、日本語として表示していれば変換する (`make` は「負け」)。続けてもう一度押すと、その空白を除いて変換する |
| 入力中 | 英単語と `,` `.` `!` `?` の後の Space | 記号を半角にして、空白を入力する (`Hi、` → `Hi, `)。続けてもう一度押すと、記号を戻し、空白を除いて変換する |
| 入力中 | Shift+Space | 日本語の後でも空白を入力する (`make` → `make `) |
| 入力中 | 空白を含む打鍵 | 英単語だけの区間は英語のまま残し、ほかは変換する (`printer nokami` → `printer の紙`)。固有名詞は、空白を含むものも、一覧の表記にする (`claude codewotukau` → `Claude Code を使う`)。普通の英単語でもある名前は、英単語の隣では打鍵のまま (`notion wotukau` → `Notion を使う`、`the notion of`)。大文字で打った語も打鍵のまま |
| 入力中 | Enter | 表示している変換結果を確定 |
| 入力中 | Backspace | かな 1 つ・英字 1 文字を削除 (`きょう` → `きょ` → 空、`google` → `googl`) |
| 入力中 | 英語の文の後の打鍵 | カーソルの左が英語の文なら、日本語とも読める英単語と記号も英語のまま残す (`I told ` の後の `me` と `,`)。文とみなすのは、同じ行の最後の日本語より後ろに、`I`・`the`・`to` のような語を含む 2 語以上があるとき |
| 未入力 | 英単語の途中の文字 | 変換せずに入力する (`fix\|s` の `\|` の位置の `e`) |
| 入力中 | `\` に続く綴り | LaTeX のコマンド (`\alpha` → α) と絵文字の英語名 (`\saxophone` → 🎷) を記号にする。綴りの途中 (`\sax`) なら、予測の一覧を表示する |
| 入力中 | Tab / ↓ / ↑ | 予測を選ぶ。予測が無ければ、確定してアプリに渡す |
| 入力中・変換中 | F6 / F7 / F8 / F9 / F10 | かな / カタカナ / 半角カタカナ / 英単語を残したかな (`puzzledesu` → `puzzle です`) / ローマ字に置き換える (Enter で確定) |
| 入力中・変換中 | Ctrl+H / Ctrl+M | Backspace / Enter と同じ |
| 変換中 | ↓・Tab / ↑ | 次の候補 / 前の候補 |
| 変換中 | Enter / 次の文字 | 確定 |
| 変換中 | Backspace | 入力中に戻る |
| すべて | Esc / Ctrl+[ | 確定してからアプリに渡し、直接入力に切り替える (全入力欄で共有) |
| すべて | 無変換 | 確定して、直接入力に切り替える (全入力欄で共有) |
| すべて | 変換 | 確定して、日本語入力に切り替える (全入力欄で共有) |
| すべて | 半角/全角 | 確定して、直接入力と日本語入力を切り替える (全入力欄で共有) |

無変換・変換・半角/全角キーが無いキーボードでは、IBus・fcitx5 の入力ソースの切り替えで直接入力にします。

OS のキー配列をかな配列 (`jp` の `kana`) にすると、かな入力になります。かな入力では、打ち間違いのうち、濁点・半濁点・小書きの付け忘れだけを補正します (`がつこう` → 学校)。

## インストール

### Fedora (x86_64)

podman があれば、ほかのディストリビューションの上でも rpm をビルドできます。

```bash
git clone --recurse-submodules https://github.com/aster-void/minomo
cd minomo
packaging/build.sh 44   # Fedora のバージョン
sudo dnf install ./dist/x86_64/{minomo-core,ibus-minomo}-*.rpm     # IBus
sudo dnf install ./dist/x86_64/{minomo-core,fcitx5-minomo}-*.rpm   # fcitx5
```

Vulkan に対応した GPU があれば GPU で、無ければ CPU で推論します。

インストール後に `ibus restart` か `fcitx5 -rd` を実行し、入力ソースに Minomo を追加します。

### Android (開発中)

フリック入力と QWERTY のキーボードです。Android 11 以降の、i8mm 命令に対応した arm64 の端末で動きます。
QWERTY で打った英字と、それに続く数字・空白・記号は、打鍵のまま表示します (`kyouha` → kyouha)。ローマ字とみなした変換 (今日は) や辞書の表記 (GitHub) は、候補を押して選びます。
下の開発環境に加えて、[mise](https://mise.jdx.dev/) と Android SDK が必要です。

```bash
ANDROID_HOME=~/Android/Sdk android/build.sh   # android/build/outputs/apk/release/minomo-release.apk
```

### 開発環境

Nix と [MoonBit](https://www.moonbitlang.com/download) が必要です。

```bash
nix develop -c ./install.sh ~/.local
```

`ibus-daemon` の環境変数 `IBUS_COMPONENT_PATH` に、`~/.local/share/ibus/component` と `/usr/share/ibus/component` を `:` 区切りで設定します。

辞書に語を足す方法は [dictionary/AGENTS.md](dictionary/AGENTS.md) にあります。

## 設定

`$XDG_CONFIG_HOME/minomo/config.toml` (既定は `~/.config/minomo/config.toml`) に書き、IBus か fcitx5 を再起動します。書いていない項目は、次の既定の値になります。

```toml
engine = "kurione"              # か "plain-zenz"
# record = "/home/you/typos.jsonl"  # 打ち間違いの記録先の絶対パス。書かなければ記録しない

[format]
space_japanese_english = true   # Git を使う
space_units = true              # 10 kg
space_parentheses = true        # 助け (tasuke) です
names = true                    # github → GitHub。false なら打鍵のまま
ellipsis = "..."                # … の表記
```

誤りがあれば、設定全体を既定の値にして起動し、入力中に理由を表示します。
`./dev.sh --convert` は、この設定を読みません。`--config <ファイル>` で指定します。

### 打ち間違いの記録

`record` を指定すると、打ち間違いか変換結果を直したとみられる入力を、そのファイルに 1 件 1 行の JSON で追記します。
記録するのは、打鍵を削除した入力、1 番目以外の候補を確定した入力、変換してから確定するまでに 3 秒以上かかった入力です。

ファイルには、打鍵と時刻・確定した文字列・候補に加えて、カーソルの左の文章がそのまま入ります。パスワード欄の入力は記録しません。

## 構成

`src/` の中の依存関係は次のとおりです。

```
IBus ───────────────┐
fcitx5 ── fcitx5/ ──┴─ (D-Bus) ─ cmd/minomo ─┬─ connection/dbus ── connection ── session ── plugins ── core ── engine
                                             ├─ plugins/enabled ── plugins/* ── plugins
                                             ├─ platform/unix ── ctx ── config
                                             └─ engines ─┬─ engine_kurione ────┬─ dictionary
                                                         │                     ├─ english
                                                         │                     ├─ path
                                                         │                     ├─ romaji
                                                         │                     └─ zenz
                                                         └─ engine_plain_zenz ─┬─ path
                                                                               ├─ romaji
                                                                               └─ zenz
```

- エンジン・プラグイン・接続・OS の機能は trait か関数の組で、使う実装を `engines`・`plugins/enabled`・`cmd/minomo` で選びます。
- `session` は、キーなどの `Event` を受け取って `Effect` (確定・表示) を返し、OS との入出力をしません。OS がコールバックで呼ぶ環境 (Windows の TSF・macOS の IMKit) に移植するときは、`connection` を使わずに直接呼びます。
- `fcitx5/` は、[PROTOCOL.md](PROTOCOL.md) の D-Bus プロトコルのクライアントになる、fcitx5 のアドオンです。
- `engine_kurione` は、打鍵の各位置から始まる語をつないだ文のうち、辞書のコストが低いものを zenz に採点させます。`engine_plain_zenz` は、zenz に読みから変換結果を生成させます。

## ライセンス

Minomo は GPL-3.0-or-later です。rpm には次のものを同梱します。

- [zenz-v3.2-small](https://huggingface.co/Miwa-Keita/zenz-v3.2-small-gguf) (Miwa Keita、CC BY-SA 4.0)
- [llama.cpp](https://github.com/ggml-org/llama.cpp) (MIT)
- [Mozc](https://github.com/google/mozc) の辞書 (BSD-3-Clause。IPAdic と沖縄辞書を含む)
- 記号の表。出典は Mozc の記号辞書 (BSD-3-Clause)・[Unicode CLDR](https://cldr.unicode.org/) と Unicode Character Database (Unicode-3.0)・日本語版 Wikipedia の記号の記事 (CC BY-SA 4.0)
- 絵文字の表。出典は Unicode CLDR と Unicode の emoji-test.txt (Unicode-3.0)・Mozc の絵文字の表 (BSD-3-Clause)・[gemoji](https://github.com/github/gemoji)・[emoji-data](https://github.com/iamcal/emoji-data)・[emojibase](https://github.com/milesj/emojibase)・[emojilib](https://github.com/muan/emojilib)・[JoyPixels](https://github.com/joypixels/emoji-toolkit) の画像以外 (MIT)
- ネットスラングの表。語と読みの一部は日本語版 Wiktionary と Wikipedia の記事 (CC BY-SA 4.0) による
- [Meltype](https://github.com/meltype/Meltype) の辞書 (GPL-3.0-or-later・CC BY-SA 4.0 ほか。ファイルごとの出典とライセンスは、rpm の `LICENSE.meltype-dictionary` にある)
- [EDICT2](https://www.edrdg.org/wiki/index.php/JMdict-EDICT_Dictionary_Project) を Mozc の辞書の形にした [mozcdic-ut-edict2](https://github.com/utuhiro78/mozcdic-ut-edict2) (Electronic Dictionary Research and Development Group、CC BY-SA 4.0)
- 英単語の表 [SCOWL](http://wordlist.aspell.net/) (SCOWL ライセンス。rpm の `LICENSE.scowl` にある)
- ブランド名の表 [simple-icons](https://github.com/simple-icons/simple-icons) (CC0-1.0) と、パッケージ名の表 [nixpkgs](https://github.com/NixOS/nixpkgs) (MIT)
- 英単語とカタカナの語の対応表 [e2k](https://github.com/Patchethium/e2k) (Patchethium、CC BY-SA 4.0)。出典は日本語版 Wiktionary と JMdict/EDICT
- 固有名詞と地名の [Mozc UT Dictionaries](https://github.com/utuhiro78/merge-ut-dictionaries)。出典は [SudachiDict](https://github.com/WorksApplications/SudachiDict) (Apache-2.0・BSD-3-Clause)・[mecab-ipadic-NEologd](https://github.com/neologd/mecab-ipadic-neologd) (Apache-2.0)・日本語版 Wikipedia (CC BY-SA 4.0)・日本郵便の郵便番号データ
- [toml-parser](https://github.com/moonbit-community/toml-parser) (Apache-2.0)
- LaTeX のコマンドの表の元になった [Julia](https://github.com/JuliaLang/julia) の `latex_symbols.jl` (MIT) と、[HTML Standard](https://html.spec.whatwg.org/) の文字参照の表 (BSD-3-Clause)
- [shaderc](https://github.com/google/shaderc) (Apache-2.0) と、その依存の [glslang](https://github.com/KhronosGroup/glslang) (BSD-3-Clause ほか)・[SPIRV-Tools](https://github.com/KhronosGroup/SPIRV-Tools) (Apache-2.0)・[SPIRV-Headers](https://github.com/KhronosGroup/SPIRV-Headers) (MIT)
