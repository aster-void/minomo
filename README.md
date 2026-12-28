# mushin (無心)

[zenz](https://huggingface.co/Miwa-Keita/zenz-v3.2-small-gguf) を呼び出すだけの、IBus・fcitx5 用の日本語入力です。
学習・ユーザー辞書・設定・候補一覧はありません。

| 状態 | キー | 動作 |
|---|---|---|
| 入力中 | 文字 | ライブ変換 |
| 入力中 | Space | 変換 (続けて押すと、ひらがな・打鍵のままに切り替わる) |
| 入力中 | Enter | 表示している変換結果を確定 |
| 入力中 | Backspace | 打鍵を 1 文字削除 (`kyou` → `kyo`) |
| 変換中 | Enter / 次の文字 | 確定 |
| 変換中 | Backspace | 入力中に戻る |
| すべて | Esc | 確定してからアプリに渡し、直接入力に切り替える (全入力欄で共有) |
| すべて | 無変換 | 確定して、直接入力に切り替える (全入力欄で共有) |
| すべて | 変換 | 確定して、日本語入力に切り替える (全入力欄で共有) |

無変換・変換キーが無いキーボードでは、IBus・fcitx5 の入力ソースの切り替えで直接入力にします。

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

`ibus-daemon` の環境変数 `IBUS_COMPONENT_PATH` に、`~/.local/share/ibus/component` と
`/usr/share/ibus/component` を `:` 区切りで設定します。

## 構成

`src/` の中の依存関係は次のとおりです。

```
IBus ───────────────┐
fcitx5 ── fcitx5/ ──┴─ (D-Bus) ─ cmd/mushin ─┬─ server ────── core ─┬─ engine
                                             │                      ├─ preprocess
                                             │                      └─ postprocess
                                             ├─ ime_switch ── middleware ── core
                                             └─ engine_zenz ── engine
```

- `engine`: 変換エンジンの trait。エンジンは `preprocess` を通した打鍵を受け取り、ローマ字の解釈や日英分割も担当します。
- `core`: 入力の状態マシン。UI とエンジンの実装を知りません。
- `preprocess`: `->` を `→`、`.` を `。` にするなど、記号の置き換えです。結果をエンジンに渡します。
- `postprocess`: エンジンの変換結果の、日本語と英数字の間・数字と単位の間にスペースを入れます (`10kgの荷物` → `10 kg の荷物`)。
- `middleware`: `core` のキー処理を包む層の trait で、`server` が呼び出します。キーを書き換えて `core` に渡したり、結果を加工したりします。
- `ime_switch`: 無変換・変換キーで直接入力と切り替える middleware。
- `server`: UI の実装。[PROTOCOL.md](PROTOCOL.md) の D-Bus プロトコルで、キーを受け取って表示と確定を送ります。
- `engine_zenz`: エンジンの実装。
- `fcitx5`: PROTOCOL.md のクライアントになる、fcitx5 のアドオン。
- `cmd/mushin`: 使う実装を選ぶ場所。エンジンを差し替えるときは `Engine` を、キーの処理を追加するときは `Middleware` を実装して、ここを変更します。`preprocess`・`postprocess` の処理は、それぞれの `stages` から外すと無効になります。

`e2e/run.sh` は、rpm をビルドしてコンテナに入れ、仮想の画面で GUI アプリに打鍵するテストです (podman が必要です)。

## ライセンス

mushin は GPL-3.0-or-later です。rpm には次のものを同梱します。

- [zenz-v3.2-small](https://huggingface.co/Miwa-Keita/zenz-v3.2-small-gguf) (Miwa Keita、CC BY-SA 4.0)
- [llama.cpp](https://github.com/ggml-org/llama.cpp) (MIT)
