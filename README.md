# Minomo

ローマ字と英単語を切り替えずに打てる、ミニマルな日本語入力です。Linux (IBus・fcitx5) と Android で動きます。

[Mozc](https://github.com/google/mozc)・[Meltype](https://github.com/meltype/Meltype)・[Mozc-UT](https://github.com/utuhiro78/merge-ut-dictionaries) の辞書と英単語の一覧で変換の候補を作り、言語モデルの [zenz](https://huggingface.co/Miwa-Keita/zenz-v3.2-small-gguf) が文脈に合うものを選びます。変換はすべて端末の中で行います。

- 英単語の混ざった文をそのまま打てる: `githubdepushsuru` → GitHub で push する
- 打っている間に変換結果を表示する (ライブ変換)
- 記号と絵文字を名前で出せる: `\alpha` → α、`mugendai` → ∞、`sakkusu` → 🎷
- 方言・口語・ネットスラングに対応する

学習・ユーザー辞書・文節ごとの変換はありません。

## インストール

### Fedora 44・45 (x86_64)

```bash
version=0.1.0
url=https://github.com/aster-void/minomo/releases/download/v$version
release=$version-1.fc$(rpm -E %fedora).x86_64.rpm

sudo dnf install $url/minomo-core-$release $url/ibus-minomo-$release      # IBus (GNOME など)
sudo dnf install $url/minomo-core-$release $url/fcitx5-minomo-$release    # fcitx5
```

`ibus restart` か `fcitx5 -rd` を実行し、入力ソースに Minomo を追加します。更新は、新しいバージョンで同じコマンドを実行します。

Vulkan に対応した GPU があれば GPU で、無ければ CPU で推論します。

### Android

Android 11 以降の、i8mm 命令に対応した arm64 の端末で動きます。

1. [Releases](https://github.com/aster-void/minomo/releases) の `minomo-<バージョン>-arm64.apk` をインストールする
2. Minomo を開き、「キーボードの設定を開く」から Minomo を有効にする
3. 入力欄でキーボードを Minomo に切り替える

ほかの環境でのビルドは [CONTRIBUTING.md](CONTRIBUTING.md) にあります。

## 使い方

### Linux

| キー | 動作 |
|---|---|
| Space | 変換。続けて押すと次の候補。英単語の後では空白を入力し、もう一度押すと変換 |
| Enter | 表示している変換結果を確定 |
| Shift+Space | 空白を入力 |
| Tab / ↓ / ↑ | 予測・候補を選ぶ |
| F6 / F7 / F8 / F9 / F10 | かな / カタカナ / 半角カタカナ / 英単語を残したかな / ローマ字 |
| 半角/全角 | 直接入力と日本語入力の切り替え |
| 変換 / 無変換 | 日本語入力 / 直接入力に切り替え |

すべてのキーの動作は [docs/keys.md](docs/keys.md) にあります。

### Android

- フリック入力と QWERTY のキーボードがあり、「かな」「ABC」「?#」「123」のキーで切り替えます。
- QWERTY で打った英字と、それに続く数字・空白・記号は、打鍵のまま表示します (`kyouha` → kyouha)。ローマ字とみなした変換 (今日は) や辞書の表記 (GitHub) は、候補を押して選びます。
- 入力していないときは、キーの上にクリップボードの貼り付けと履歴のボタンが出ます。

## 設定 (Linux)

`~/.config/minomo/config.toml` (`XDG_CONFIG_HOME` があれば、その下の `minomo/config.toml`) に書き、IBus か fcitx5 を再起動します。書いていない項目は、次の既定の値になります。

```toml
# record = "/home/you/typos.jsonl"  # 打ち間違いの記録先の絶対パス。書かなければ記録しない

[format]
space_japanese_english = true   # Git を使う
space_units = true              # 10 kg
space_parentheses = true        # 助け (tasuke) です
names = true                    # github → GitHub。false なら打鍵のまま
ellipsis = "..."                # … の表記
```

誤りのある項目は既定の値になり、入力中に理由を表示します。

### 打ち間違いの記録

`record` を指定すると、打ち間違いか変換結果を直したとみられる入力を、そのファイルに 1 件 1 行の JSON で追記します。
記録するのは、打鍵を削除した入力、1 番目以外の候補を確定した入力、変換してから確定するまでに 3 秒以上かかった入力です。

ファイルには、打鍵と時刻・確定した文字列・候補に加えて、カーソルの左の文章がそのまま入ります。パスワード欄の入力は記録しません。

## 入力した内容の扱い

- 入力した内容をネットワークに送りません。Android 版は、ネットワークを含めて、権限をひとつも要求しません。
- 入力した内容を保存しません。例外は、Linux で上の `record` を指定したときだけです。
- 変換のために、カーソルの前後の文章をアプリから受け取ります。
- Android 版はクリップボードの履歴を 20 件・1 時間まで持ちます。文字列はメモリだけに、画像はアプリのキャッシュに置き、パスワード欄では履歴を表示しません。

## 既知の制限

- Android の Discord のチャンネル名の欄では変換しません。
- 変換の制限は [docs/known-limitations.md](docs/known-limitations.md) にあります。

## ライセンス

GPL-3.0-or-later です。同梱している辞書・モデル・ライブラリの出典とライセンスは [docs/third-party.md](docs/third-party.md) にあります。
