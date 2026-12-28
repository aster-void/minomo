# mushin (無心)

IBus・fcitx5 用のミニマルな日本語入力です。
[Mozc](https://github.com/google/mozc) の辞書と英単語の一覧で変換の候補を作り、[zenz](https://huggingface.co/Miwa-Keita/zenz-v3.2-small-gguf) で選びます (`githubdepushsuru` → GitHubでpushする)。
学習・ユーザー辞書・設定・候補一覧はありません。

| 状態 | キー | 動作 |
|---|---|---|
| 入力中 | 文字 | ライブ変換 |
| 入力中 | Space | 変換 (続けて押すと、ほかの候補・ひらがな・打鍵のままの順に切り替わる) |
| 入力中 | Enter | 表示している変換結果を確定 |
| 入力中 | Backspace | 打鍵を 1 文字削除 (`kyou` → `kyo`) |
| 入力中 | Esc | 入力を破棄 |
| 変換中 | Enter / 次の文字 | 確定 |
| 変換中 | Backspace / Esc | 入力中に戻る |

直接入力との切り替えは、IBus・fcitx5 の入力ソースの切り替えで行います。

## インストール

### Fedora (x86_64)

podman があれば、ほかのディストリビューションの上でも rpm をビルドできます。

```bash
git clone --recurse-submodules https://github.com/aster-void/mushin
cd mushin
packaging/build.sh 44   # Fedora のバージョン
sudo dnf install ./dist/x86_64/{mushin-core,ibus-mushin}-*.rpm     # IBus
sudo dnf install ./dist/x86_64/{mushin-core,fcitx5-mushin}-*.rpm   # fcitx5
```

インストール後に `ibus restart` か `fcitx5 -rd` を実行し、入力ソースに mushin を追加します。

### 開発環境

Nix と [MoonBit](https://www.moonbitlang.com/download) が必要です。

```bash
nix develop -c ./install.sh ~/.local
```

英字のまま出力する単語は [data/english.txt](data/english.txt) に 1 行 1 語で書きます。ローマ字としても読めて、日本語の文に英字で書くことがほとんど無い語 (`bar`・`my`) は、日本語の変換を妨げるので入れません。

`ibus-daemon` の環境変数 `IBUS_COMPONENT_PATH` に、`~/.local/share/ibus/component` と
`/usr/share/ibus/component` を `:` 区切りで設定します。

## 構成

`src/` の中の依存関係は次のとおりです。

```
IBus ───────────────┐
fcitx5 ── fcitx5/ ──┴─ (D-Bus) ─ cmd/mushin ─┬─ server ────── core ─┬─ engine
                                             │                      └─ preprocess
                                             └─ engine_lattice ─┬─ engine
                                                                ├─ dictionary
                                                                └─ zenz
```

- `engine`: 変換エンジンの trait。エンジンは `preprocess` を通した打鍵を受け取り、ローマ字の解釈や日英分割も担当します。
- `core`: 入力の状態マシン。UI とエンジンの実装を知りません。
- `preprocess`: `->` を `→`、`.` を `。` にするなど、記号の置き換えです。結果をエンジンに渡します。
- `server`: UI の実装。[PROTOCOL.md](PROTOCOL.md) の D-Bus プロトコルで、キーを受け取って表示と確定を送ります。
- `engine_lattice`: エンジンの実装。打鍵の各位置から始まる日本語の語と英単語をつなぎ、コストの低い 8 文を zenz に採点させます。
- `dictionary`: 辞書のファイルの作成 (`cmd/build_dictionary`) と読み込み。
- `zenz`: libllama で zenz を呼び出します。
- `fcitx5`: PROTOCOL.md のクライアントになる、fcitx5 のアドオン。
- `cmd/mushin`: 使う実装を選ぶ場所。エンジンを差し替えるときは、`Engine` を実装してここを変更します。

`e2e/run.sh` は、rpm をビルドしてコンテナに入れ、仮想の画面で GUI アプリに打鍵するテストです (podman が必要です)。

## ライセンス

mushin は GPL-3.0-or-later です。rpm には次のものを同梱します。

- [zenz-v3.2-small](https://huggingface.co/Miwa-Keita/zenz-v3.2-small-gguf) (Miwa Keita、CC BY-SA 4.0)
- [llama.cpp](https://github.com/ggml-org/llama.cpp) (MIT)
- [Mozc](https://github.com/google/mozc) の辞書 (BSD-3-Clause。IPAdic と沖縄辞書を含む)
