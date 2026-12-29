# mushin の D-Bus プロトコル

mushin は、IBus のエンジンのインターフェースと同じ形のメソッドとシグナルを、名前だけ変えてセッションバスに公開します。
`mushin --ibus` では、同じ実装を IBus の名前で ibus-daemon のバスに公開します。

| | `mushin` | `mushin --ibus` |
|---|---|---|
| バス | セッションバス | ibus-daemon のバス |
| サービス名 | `io.github.aster_void.Mushin1` | `org.freedesktop.IBus.Mushin` |
| インターフェースの接頭辞 | `io.github.aster_void.Mushin1` | `org.freedesktop.IBus` |
| 起動 | D-Bus activation | ibus-daemon |
| シグナルの宛先 | `CreateEngine` の呼び出し元 | なし (ibus-daemon は宛先のあるシグナルを処理しない) |

## メソッド

| インターフェース | メソッド | 引数 → 戻り値 | |
|---|---|---|---|
| `.Factory` (パスは任意) | `CreateEngine` | `s` → `o` | 入力欄ごとに呼び出す。引数は無視する |
| `.Engine` | `ProcessKeyEvent` | `uuu` → `b` | keysym、keycode (無視する)、修飾キー。`false` ならキーをアプリに渡す |
| `.Engine` | `SetSurroundingText` | `vuu` | 周囲の文字列、カーソル、選択範囲の端 (文字数) |
| `.Engine` | `Reset` | | 入力を破棄する。未確定文字列の確定はクライアントが行う |
| `.Service` | `Destroy` | | 入力欄を破棄する |

`.Engine` と `.Service` は、`CreateEngine` が返したパスに対して呼び出します。

## シグナル (`.Engine`)

| シグナル | 引数 | |
|---|---|---|
| `CommitText` | `v` | 確定する文字列 |
| `UpdatePreeditText` | `vubu` | 未確定文字列、カーソル、表示するか、`1` (フォーカスが外れたらクライアントが確定する) |
| `UpdateAuxiliaryText` | `vb` | エラーか、選択中の候補の説明 (説明は `mushin` だけが送る)。空文字列なら消す |
| `UpdateLookupTable` | `vb` | 候補の一覧 (IBusLookupTable。説明のある候補は `— (em dash)` の形)、表示するか。`mushin --ibus` だけが送る |

文字列の `v` は IBusText (`(sa{sv}sv)` の 3 番目が本文) です。

## クライアントの義務

- `ProcessKeyEvent` のシグナルは、応答より先に届きます。キーをアプリに渡す前に処理しないと、確定した文字列とキーの順序が入れ替わります。
- ライブ変換の結果は、`ProcessKeyEvent` の応答のあとに `UpdatePreeditText` で届きます。
- mushin の再起動後は、同じパスが別の入力欄を指すことがあります。`CreateEngine` の応答の送信元 (unique name) を宛先にします。
- 呼び出しに失敗したら、表示中の未確定文字列を確定し、次のキーで `CreateEngine` からやり直します。
