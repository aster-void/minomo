## エージェントメモ欄

- `moon` は `nix develop -c moon ...` で実行する (libllama のヘッダーとモデルのパスは devShell が提供する)。未コミットの変更があると、`nix develop` の起動だけで毎回 4 秒かかるので、続けて実行するコマンドは 1 つの `nix develop -c bash -c '...'` にまとめる
- ベンチで変換するときは `--config bench/config.toml` を付ける (スペース3種と省略記号の置換を切る。名前の大文字化は残す)
- 変換や打鍵の挙動は `./dev.sh` で確認する (stdin を 1 行ずつ処理。例: `echo korehapendesu | ./dev.sh --type-chars`。`--fcitx5` を続けると fcitx5 の上で実行する)。用途が増えたら、使い捨てのスクリプトを書かずに `src/cmd/dev` にフラグを足す
- エンジン・辞書・プラグインの `on_convert` の変更は `cat regression/*.tsv | ./dev.sh --regression` で確認し、直した変換をここに足す。zenz の採点に左右される変換 (同音異義語の選択) は、モデルの変更で変わるので足さない
- 推論とキー処理は同じスレッドで動く。未処理のキーがある間は `core.idle` を呼ばないことで、推論の滞留を防いでいる
- 失敗しても打鍵を失わないこと、確定する文字列が打鍵の全体に対応することを優先する
- `third_party/moondbus` は、https://github.com/conglinyizhi/moondbus/pull/2 がリリースされるまでの submodule。リリース後は `moon.work` から外して `moon.mod` のバージョンを上げる
- `third_party/toml` を submodule にしているのは、rpm をネットワークの無い環境でビルドするため
- GPU (Vulkan) で推論するのは rpm だけ。devShell の libllama は CPU 専用なので、GPU の速度・変換結果は rpm の libllama で確認する。GPU が見つからなければ、何も表示せず CPU で推論する
- libllama・モデル・Mozc・Meltype・Mozc-UT・SCOWL・e2k・simple-icons・nixpkgs の辞書のバージョンは `flake.nix` (開発用) と `packaging/minomo.spec` (配布用) の両方にある
- キー処理・プラグイン・D-Bus・`src/fcitx5` の変更は `e2e/client.sh` で確認する。ケースもここに足す
- `e2e/run.sh` は、rpm の変更と、GUI ツールキットや表示サーバーに依存する変更を確認するときだけ使う (rpm をコンテナに入れ、仮想の画面で GUI アプリに打鍵する)
- 時間のかかるコマンド (Ryzen 7 7735HS で、ほかの処理と同時に実行したときの実測。`nix develop` の起動は含まない)

  | コマンド | 変更なし | clone や worktree を作った直後 | |
  |---|---|---|---|
  | `moon test` | 1 秒 | 1 分 | |
  | `./dev.sh --convert` | 1 秒 | 30 秒 | `dictionary` か `src/dictionary` を変えると、辞書の作り直しで +5 秒 |
  | `./dev.sh --regression` (`regression/*.tsv` の全件) | 7 秒 | (未計測) | |
  | `e2e/client.sh` | 1 分 | 3 分 | |
  | `packaging/build.sh` | 10 秒 | 3〜5 分 | `ccache` のキャッシュ (`packaging/Containerfile`) が空なら 7〜14 分 |
  | `e2e/run.sh` | 1.5 分 | 5〜6 分 | `packaging/build.sh` を含む |

- `packaging/build.sh`・`e2e/run.sh` は、実行するたびにタグの無いイメージを 2 GB ほど残す。空き容量が無くなると、コンテナの中のビルドが、原因の分かりにくいエラーで失敗する。`podman image prune` で消せるが、次の `packaging/build.sh` が遅くなる

## Goals

- Primary: 変換精度の向上
- Secondary
  - テイルレイテンシの向上
  - リソース消費の削減
  - 自然なキャラクターの選択 (全角チルダと波線の違いなど)

## Non-goals

- すべての人の入力方法に適応する
- ベンチマークに特化した最適化 (汽車ベンチなど)

## プロジェクトの方針

- すべてを疎結合でpluggableにする
- コアは最小、基本的にすべてのFeatureはプラグインで実装する
- プラグインは、足りる中で最も狭い拡張ポイントで作る: 変換結果の表記だけを直すなら `@plugins.TextRule`、候補を加えるか並べ替えるなら `@plugins.CandidateRule`、打鍵を記号に置き換えるなら `@plugins.SymbolRule`、押されたキーの動作だけを置き換えるなら `@plugins.KeyRule`。打鍵の処理全体を包むなら `@plugins.KeyMiddleware`、変換の前後を両方加工するなら `@plugins.ConvertMiddleware` を実装する
- 変換のルールは探索と採点の本体に書かない: 語を出すルールは `src/engine_kurione/sources` の `EdgeSource`、隣り合う語の種類で決まるコストは `src/engine_kurione/lattice/border.mbt` の表、語の種類で決まる加点は `lattice/score.mbt`、1 位の変換の全体を書き換えた候補は `candidates.mbt` の `rewrites`
- write good code

## What we do

- 日英自動判別 (ローマ字)
- かな入力の入力
- 方言
- 口語
- LLM-based context scoring (Kurione engine)

## What we don't do

- 文節単位の編集 (文節の選択・区切り直し・文節ごとの候補)
- キーレイアウトの変更。OS が渡す keysym をそのまま使う
