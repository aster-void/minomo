## エージェントメモ欄

- `moon` は `nix develop -c moon ...` で実行する (libllama のヘッダーとモデルのパスは devShell が提供する)
- 変換や打鍵の挙動は `./dev.sh` で確認する (stdin を 1 行ずつ処理。例: `echo korehapendesu | ./dev.sh --type-chars`。`--fcitx5` を続けると fcitx5 の上で実行する)。用途が増えたら、使い捨てのスクリプトを書かずに `src/cmd/dev` にフラグを足す
- 推論とキー処理は同じスレッドで動く。未処理のキーがある間は `core.idle` を呼ばないことで、推論の滞留を防いでいる
- 失敗しても打鍵を失わないこと、確定する文字列が打鍵の全体に対応することを優先する
- `third_party/moondbus` は、https://github.com/conglinyizhi/moondbus/pull/2 がリリースされるまでの submodule。リリース後は `moon.work` ごと削除して `moon.mod` のバージョンを上げる
- GPU (Vulkan) で推論するのは rpm だけ。devShell の libllama は CPU 専用なので、GPU の速度・変換結果は rpm の libllama で確認する。GPU が見つからなければ、何も表示せず CPU で推論する
- libllama・モデル・Mozc・Meltype・Mozc-UT の辞書のバージョンは `flake.nix` (開発用) と `packaging/mushin.spec` (配布用) の両方にある
- キー処理・プラグイン・D-Bus・`src/fcitx5` の変更は `e2e/client.sh` で確認する (1 分以内)。ケースもここに足す
- `e2e/run.sh` は、rpm の変更と、GUI ツールキットや表示サーバーに依存する変更を確認するときだけ使う (rpm をコンテナに入れ、仮想の画面で GUI アプリに打鍵する。5 分以上かかる

## プロジェクトの方針

- すべてを疎結合でpluggableにする
- コアは最小、基本的にすべてのFeatureはプラグインで実装する
- write good code
