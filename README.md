# Minomo

IBus・fcitx5 用のミニマルな日本語入力です。
[Mozc](https://github.com/google/mozc)・[Meltype](https://github.com/meltype/Meltype)・[Mozc-UT](https://github.com/utuhiro78/merge-ut-dictionaries) の辞書と英単語の一覧で変換の候補を作り、[zenz](https://huggingface.co/Miwa-Keita/zenz-v3.2-small-gguf) で選びます (`githubdepushsuru` → GitHub で push する)。
学習・ユーザー辞書はありません。

| 状態 | キー | 動作 |
|---|---|---|
| 入力中 | 文字 | ライブ変換 |
| 入力中 | Space | 変換 (続けて押すと、ほかの候補・ひらがな・打鍵のままの順に切り替わる)。IBus では候補の一覧を表示する。記号は、読みや英語名でも候補に出る (`mugendai` → ∞、`em-dash` → —) |
| 入力中 | Shift+Space | 空白を入力し、確定するまでの打鍵を変換しない (`I have a pen.`)。2 つ目からの空白は Space で入力する |
| 入力中 | Enter | 表示している変換結果を確定 |
| 入力中 | Backspace | かな 1 つ・英字 1 文字を削除 (`きょう` → `きょ` → 空、`google` → `googl`) |
| 入力中・変換中 | F6 / F7 / F8 / F9 / F10 | かな / カタカナ / 半角カタカナ / 英単語を残したかな (`puzzledesu` → `puzzle です`) / ローマ字に置き換える (Enter で確定) |
| 入力中・変換中 | Ctrl+H / Ctrl+M | Backspace / Enter と同じ |
| 変換中 | ↓ / ↑ | 次の候補 / 前の候補 |
| 変換中 | Enter / 次の文字 | 確定 |
| 変換中 | Backspace | 入力中に戻る |
| すべて | Esc / Ctrl+[ | 確定してからアプリに渡し、直接入力に切り替える (全入力欄で共有) |
| すべて | 無変換 | 確定して、直接入力に切り替える (全入力欄で共有) |
| すべて | 変換 | 確定して、日本語入力に切り替える (全入力欄で共有) |
| すべて | 半角/全角 | 確定して、直接入力と日本語入力を切り替える (全入力欄で共有) |

無変換・変換・半角/全角キーが無いキーボードでは、IBus・fcitx5 の入力ソースの切り替えで直接入力にします。

OS のキー配列をかな配列 (`jp` の `kana`) にすると、かな入力になります。打ち間違いの補正はローマ字入力だけに働きます。

## インストール

### Fedora (x86_64)

podman があれば、ほかのディストリビューションの上でも rpm をビルドできます。

```bash
git clone --recurse-submodules https://github.com/aster-void/mushin
cd mushin
packaging/build.sh 44   # Fedora のバージョン
sudo dnf install ./dist/x86_64/{minomo-core,ibus-minomo}-*.rpm     # IBus
sudo dnf install ./dist/x86_64/{minomo-core,fcitx5-minomo}-*.rpm   # fcitx5
```

Vulkan に対応した GPU があれば GPU で、無ければ CPU で推論します。

インストール後に `ibus restart` か `fcitx5 -rd` を実行し、入力ソースに Minomo を追加します。

### 開発環境

Nix と [MoonBit](https://www.moonbitlang.com/download) が必要です。

```bash
nix develop -c ./install.sh ~/.local
```

日本語の語は、Meltype の [`dictionaries/words/`](https://github.com/meltype/Meltype/tree/main/dictionaries/words) に追加し、`flake.nix` と `packaging/minomo.spec` の Meltype のコミットを更新します。次の語は取り込みません。

- 動詞・形容詞
- 略称の読み (`SHORTENED`)・誤読 (`MISSPELLED`)・`VARIANT`
- Mozc の辞書にある、読みと表記の組

方言の語尾や言い回し (`〜ばい`・`〜じゃけえ`・`でら`) は、品詞とコストを付けて `dictionary/dialect.txt` に書きます。書式はファイルの先頭にあります。Mozc の辞書に足りない品詞の語 (`帰った後で` の `後`) は、同じ書式で `dictionary/notation.txt` に書きます。

ネットスラングは、文の中でも使う語 (`特定班`・`エモい`) を同じ書式で `dictionary/memes.txt` に、入力全体が一致したときだけ使う語 (`おっ、そうだな`) を `src/plugins/memes/memes.tsv` に書きます。`エンカ` のように同じ読みの普通の語があるものは、両方に書くと、単独で打ったときに優先されます。

英字のまま出力する単語は、Meltype の辞書の綴り (`SPELLING`) からも取り込みます。Meltype に無い単語と、ローマ字としても読める単語は、`dictionary/english/` に 1 行 1 語で書きます。同じ綴りは、3 つの表を通して 1 回だけ書けます。大文字・小文字が Meltype と違うときは、`dictionary/english/` の表記を使います。

- `names.txt`: 製品・サービス・企業・言語・コマンドの名前 (`GitHub`・`npm`)
- `acronyms.txt`: 名前以外の略語 (`API`・`SaaS`)
- `words.txt`: 名前でも略語でもない語 (`commit`・`meeting`)

数字・`-`・`.` を含む語も書けます (`n8n`・`pre-release`・`.toml`)。`Denny's` は、`dennys` と打っても変換できます。

ローマ字としても読める 2〜4 文字の語のうち、日本語の文に英字で書くことがほとんど無い語 (`bar`・`my`) や、よく使う日本語と同じ綴りの語 (`demo` = でも、`site` = して) は、日本語の変換を妨げるので入れません。

これらの一覧に無い小文字の英単語は、[SCOWL](http://wordlist.aspell.net/) の約 7 万語から取り込みます (`citadel`・`compliment`)。一覧の語よりコストが高く、短い語やローマ字としても読める語は含みません。よく使う語や、日本語になってしまう語は `dictionary/english/` に書きます。

大文字で始まる綴りと、変数名 (`foo_bar`・`camelCase`) は、表に無くても英字のまま出力します。

`ibus-daemon` の環境変数 `IBUS_COMPONENT_PATH` に、`~/.local/share/ibus/component` と
`/usr/share/ibus/component` を `:` 区切りで設定します。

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
                                                         │                     ├─ romaji
                                                         │                     └─ zenz
                                                         └─ engine_plain_zenz ─┬─ romaji
                                                                               └─ zenz
```

- `engine`: 変換エンジンの trait。エンジンは、プラグインが加工した打鍵を受け取り、ローマ字の解釈や日英分割も担当します。
- `core`: 未確定文字列の状態マシン。UI とエンジンの実装を知りません。
- `plugins`: プラグインの trait。キー処理を包む `on_key` と、変換を包む `on_convert` のうち、必要なものを実装します。配列の先頭のプラグインが最も外側で、`next` が内側を呼びます。`on_convert` は、`next` に渡す打鍵と、`next` が返した候補を加工します。
  - `plugins/enabled`: 有効にするプラグインと、キーの割り当て。設定から、プラグインに渡す値を選びます。使わないプラグインは、ここから外してビルドします。
  - `plugins/english_sentence`: 空白を含む打鍵を英語の文とみなし、変換せずに確定します。
  - `plugins/ime_switch`: 直接入力と切り替えます。切り替える動作は、`plugins/key_bindings` でキーに割り当てます。
  - `plugins/key_bindings`: `plugins/enabled` で指定したキーに、動作を割り当てます (`("C-h", delete_before_cursor)`)。動作は、プラグインの `on_key` と同じ形の関数で、どのパッケージからでも追加できます。
  - `plugins/transliterate`: かな・カタカナなどに置き換える動作。
  - `plugins/record`: 打ち間違いを直した入力の打鍵を記録します (上記)。
  - `plugins/symbols`: かな入力の `゛`・`゜` を直前のかなとまとめ (`SoundMark`)、`->` を `→`、`.` を `。` にするなど、記号を置き換えます。パスと URL の記号 (`./..`・`https://`) は変えません。`Spelling` は、変換結果の記号を、`plugins/enabled` の表に書いた表記 (`…` → `...`) にします。`.` は、変換結果で英数字に挟まれていれば `.` のままにします (`Foo.sendTo`)。
  - `plugins/notation`: LaTeX のコマンド (`\neq`・`\alpha`・`\mathbb{R}`) と HTML の文字参照 (`&ne;`・`&#8800;`) を記号にします。`Latex` と `Html` は別のプラグインです。コマンドの後ろにローマ字を続けて打てます (`\alphatosuru` → αとする)。最長の綴りをコマンドとみなすので、`\inta` は「∫あ」になります。表は `latex.tsv` と `html.tsv` にあり、ビルド時に埋め込みます。
  - `plugins/symbol_names`: 入力全体が記号の読みか英語名なら、その記号を、説明を付けて候補の後ろに加えます。IBus では候補の一覧に (`— (em dash、全角ダッシュ)`)、fcitx5 では選択中の候補の説明を補助テキストに表示します。記号の表は `symbols.tsv` です。
  - `plugins/memes`: 入力全体がネットミームの読みなら、その表記を候補の先頭に出します (`enka` → エンカ)。ライブ変換にも出します。左文脈が文の途中なら出しません。
  - `plugins/spacing`: 日本語と英数字の間・数字と単位の間・半角の括弧の外側にスペースを入れます (`10kgの荷物` → `10 kg の荷物`)。笑いの `w` (`草ww`) の前後には入れません。
- `session`: 入力欄 1 つの状態。キーなどの `Event` を受け取り、確定・表示の `Effect` を返します。OS との入出力をしません。OS がコールバックで呼ぶ環境 (Windows の TSF・macOS の IMKit) に移植するときは、これを直接呼びます。
- `connection`: 入力欄との通信の trait と、受信を待って `session` に渡すループ。
  - `connection/dbus`: [PROTOCOL.md](PROTOCOL.md) の D-Bus プロトコル。keysym を OS に依存しないキー (`key`) に変えます。
  - `connection/headless`: OS を使わない実装。テストに使います。
- `engines`: 設定の `engine` で、使うエンジンの実装を選びます。
- `ctx`: OS の機能 (環境変数・時刻・ファイル) と設定をまとめて渡します。OS ごとの実装は `platform/` にあります。
- `config`: 設定の項目と、config.toml の読み込み。
- `engine_kurione`: エンジンの実装 (既定)。打鍵の各位置から始まる日本語の語と英単語をつなぎ、コストの低い 8 文を zenz に採点させます。固有名詞とかなの語は、左文脈と同じ表記 (`齋藤`・`たしかに`) のコストを下げます。日本語の打ち間違いを 2 か所まで直した文も、直さない文より低コストなら加えます (`yomodachi` → 友達)。ライブ変換では、末尾を打っている途中の語とみなします (`korehats` → これはts、変換キーを押すと これは TS)。
- `engine_plain_zenz`: エンジンの実装。読みを zenz に渡し、生成した文字列をそのまま変換結果にします。英単語は区別しません。
- `dictionary`: 辞書のファイルの作成 (`cmd/build_dictionary`) と読み込み。取得元の書式は `dictionary/mozc`・`dictionary/meltype`・`dictionary/mozc_ut` が読みます。
- `zenz`: libllama で zenz を呼び出し、文の採点と、読みからの変換結果の生成をします。
- `romaji`: ローマ字をかなとして解釈します。
- `fcitx5`: PROTOCOL.md のクライアントになる、fcitx5 のアドオン。
- `cmd/minomo`: 接続の実装を選ぶ場所。エンジンを追加するときは、`Engine` を実装して `engines` を変更します。

`regression/*.tsv` は、打鍵と期待する変換結果 (と左文脈) の組です。`cat regression/*.tsv | ./dev.sh --regression` で、結果が違う行だけを出力します。
`bench/ime-benchmark.py` は、[ime-benchmark-system](https://github.com/Capitata-dev/ime-benchmark-system) の問題を変換し、公開されているほかの IME の結果と並べた正解率の表を出力します。
`e2e/client.sh` は、隔離した IBus と fcitx5 に D-Bus で打鍵し、確定した文字列を期待値と比べるテストです (コンテナと画面は使いません)。
`e2e/run.sh` は、rpm をビルドしてコンテナに入れ、仮想の画面で GUI アプリに打鍵するテストです (podman が必要です)。

## ライセンス

Minomo は GPL-3.0-or-later です。rpm には次のものを同梱します。

- [zenz-v3.2-small](https://huggingface.co/Miwa-Keita/zenz-v3.2-small-gguf) (Miwa Keita、CC BY-SA 4.0)
- [llama.cpp](https://github.com/ggml-org/llama.cpp) (MIT)
- [Mozc](https://github.com/google/mozc) の辞書 (BSD-3-Clause。IPAdic と沖縄辞書を含む)
- 記号の表。出典は Mozc の記号辞書 (BSD-3-Clause)・[Unicode CLDR](https://cldr.unicode.org/) と Unicode Character Database (Unicode-3.0)・日本語版 Wikipedia の記号の記事 (CC BY-SA 4.0)
- ネットスラングの表。語と読みの一部は日本語版 Wiktionary と Wikipedia の記事 (CC BY-SA 4.0) による
- [Meltype](https://github.com/meltype/Meltype) の辞書 (GPL-3.0-or-later・CC BY-SA 4.0 ほか。ファイルごとの出典とライセンスは、rpm の `LICENSE.meltype-dictionary` にある)
- [EDICT2](https://www.edrdg.org/wiki/index.php/JMdict-EDICT_Dictionary_Project) を Mozc の辞書の形にした [mozcdic-ut-edict2](https://github.com/utuhiro78/mozcdic-ut-edict2) (Electronic Dictionary Research and Development Group、CC BY-SA 4.0)
- 英単語の表 [SCOWL](http://wordlist.aspell.net/) (SCOWL ライセンス。rpm の `LICENSE.scowl` にある)
- 固有名詞と地名の [Mozc UT Dictionaries](https://github.com/utuhiro78/merge-ut-dictionaries)。出典は [SudachiDict](https://github.com/WorksApplications/SudachiDict) (Apache-2.0・BSD-3-Clause)・[mecab-ipadic-NEologd](https://github.com/neologd/mecab-ipadic-neologd) (Apache-2.0)・日本語版 Wikipedia (CC BY-SA 4.0)・日本郵便の郵便番号データ
- [toml-parser](https://github.com/moonbit-community/toml-parser) (Apache-2.0)
- LaTeX のコマンドの表の元になった [Julia](https://github.com/JuliaLang/julia) の `latex_symbols.jl` (MIT) と、[HTML Standard](https://html.spec.whatwg.org/) の文字参照の表 (BSD-3-Clause)
- [shaderc](https://github.com/google/shaderc) (Apache-2.0) と、その依存の [glslang](https://github.com/KhronosGroup/glslang) (BSD-3-Clause ほか)・[SPIRV-Tools](https://github.com/KhronosGroup/SPIRV-Tools) (Apache-2.0)・[SPIRV-Headers](https://github.com/KhronosGroup/SPIRV-Headers) (MIT)
