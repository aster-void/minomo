# 開発

## ビルド

どのビルドも、submodule を含む clone が必要です。

```bash
git clone --recurse-submodules https://github.com/aster-void/minomo
```

### rpm

podman があれば、Fedora 以外のディストリビューションの上でもビルドできます。

```bash
packaging/build.sh 44   # Fedora のバージョン。dist/ に出力する
```

### Android

[Nix](https://nixos.org/download/)・[MoonBit](https://www.moonbitlang.com/download)・[mise](https://mise.jdx.dev/)・Android SDK が必要です。

```bash
ANDROID_HOME=~/Android/Sdk android/build.sh   # android/build/outputs/apk/release/minomo-release.apk
```

環境変数 `MINOMO_KEYSTORE` を指定しなければ、デバッグ用の鍵で署名します。配布している APK とは鍵が違うので、上書きインストールできません。

### 手元の環境へのインストール

Nix と MoonBit が必要です。

```bash
nix develop -c ./install.sh ~/.local
```

`ibus-daemon` の環境変数 `IBUS_COMPONENT_PATH` に、`~/.local/share/ibus/component` と `/usr/share/ibus/component` を `:` 区切りで設定します。

## 変更と確認

- 方針と確認の方法は [AGENTS.md](AGENTS.md)、Android 版は [android/AGENTS.md](android/AGENTS.md) にあります。
- 辞書に語を足す方法は [dictionary/AGENTS.md](dictionary/AGENTS.md) にあります。
- `./dev.sh --convert` は、`~/.config/minomo/config.toml` を読みません。`--config <ファイル>` で指定します。

## 構成

`src/` の中の依存関係は次のとおりです。

```
IBus ───────────────┐
fcitx5 ── fcitx5/ ──┴─ (D-Bus) ─ cmd/minomo ─┬─ connection/dbus ── connection ── session ── plugins ── core ── engine
                                             ├─ plugins/enabled ── plugins/* ── plugins
                                             ├─ platform/unix
                                             ├─ config
                                             └─ engine_kurione ─┬─ chars
                                                                ├─ dictionary
                                                                ├─ english
                                                                ├─ path
                                                                ├─ romaji
                                                                └─ zenz
```

- エンジン・プラグイン・接続は trait です。エンジンと接続の実装は `cmd/minomo` で、プラグインは `plugins/enabled` で選びます。
- `session` は、キーなどの `Event` を受け取って `Effect` (確定・表示) を返し、OS との入出力をしません。OS がコールバックで呼ぶ環境 (Windows の TSF・macOS の IMKit) に移植するときは、`connection` を使わずに直接呼びます。
- `fcitx5/` は、[PROTOCOL.md](PROTOCOL.md) の D-Bus プロトコルのクライアントになる、fcitx5 のアドオンです。
- `engine_kurione` は、打鍵の各位置から始まる語をつないだ文のうち、辞書のコストが低いものを zenz に採点させます。
