# Minomo の D-Bus プロトコル

Minomo は、IBus のエンジンのインターフェースと同じ形のメソッドとシグナルを、名前だけ変えてセッションバスに公開します。
`minomo --ibus` では、同じ実装を IBus の名前で ibus-daemon のバスに公開します。

| | `minomo` | `minomo --ibus` |
|---|---|---|
| バス | セッションバス | ibus-daemon のバス |
| サービス名 | `io.github.aster_void.Minomo1` | `org.freedesktop.IBus.Minomo` |
| インターフェースの接頭辞 | `io.github.aster_void.Minomo1` | `org.freedesktop.IBus` |
| 起動 | D-Bus activation | ibus-daemon |
| シグナルの宛先 | `CreateEngine` の呼び出し元 | なし (ibus-daemon は宛先のあるシグナルを処理しない) |

## メソッド

| インターフェース | メソッド | 引数 → 戻り値 | |
|---|---|---|---|
| `.Factory` (パスは任意) | `CreateEngine` | `s` → `o` | 入力欄ごとに呼び出す。引数は無視する |
| `.Engine` | `ProcessKeyEvent` | `uuu` → `b` | keysym、keycode (無視する)、修飾キー。`false` ならキーをアプリに渡す |
| `.Engine` | `SetSurroundingText` | `vuu` | 周囲の文字列、カーソル、選択範囲の端 (文字数) |
| `.Engine` | `SetCapabilities` | `u` | IBusCapabilite。周囲の文字列を送れるか (`1 << 5`) だけを使う。省略できる |
| `.Engine` | `Reset` | | 入力を破棄する。未確定文字列の確定はクライアントが行う |
| `.Engine` | `CandidateClicked` | `uuu` | 候補の一覧でクリックした候補の番号 (0 から。`minomo` では一覧の全体で、`minomo --ibus` では表示中のページの中で数える)、ボタン (無視する)、修飾キー (無視する) |
| `.Service` | `Destroy` | | 入力欄を破棄する |

`.Engine` と `.Service` は、`CreateEngine` が返したパスに対して呼び出します。

## シグナル (`.Engine`)

| シグナル | 引数 | |
|---|---|---|
| `CommitText` | `v` | 確定する文字列 |
| `UpdatePreeditText` | `vubu` | 未確定文字列、カーソル、表示するか、`1` (フォーカスが外れたらクライアントが確定する) |
| `UpdateAuxiliaryText` | `vb` | エラー、表示するか |
| `UpdateLookupTable` | `vb` | 候補か予測の一覧 (IBusLookupTable。説明のある候補は `— (em dash)` の形)、表示するか。`page_size` 個ずつのページに分け、`cursor_pos` の候補のあるページを表示する。入力中で、候補を選んでいない間は `cursor_visible` が `false` |

文字列の `v` は IBusText (`(sa{sv}sv)` の 3 番目が本文) です。

## クライアントの義務

- `ProcessKeyEvent` のシグナルは、応答より先に届きます。キーをアプリに渡す前に処理しないと、確定した文字列とキーの順序が入れ替わります。
- ライブ変換の結果は、`ProcessKeyEvent` の応答のあとに `UpdatePreeditText` で届きます。
- Minomo の再起動後は、同じパスが別の入力欄を指すことがあります。`CreateEngine` の応答の送信元 (unique name) を宛先にします。
- 呼び出しに失敗したら、表示中の未確定文字列を確定し、次のキーで `CreateEngine` からやり直します。
