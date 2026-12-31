# マイナーな日本語のベンチ集め

単一の「方言・2ch・サブカル寄せ集め」ベンチマークは見つからなかったので、公開データセットから寄せ集めて測った。

## 条件

- 各データセットから 150 行（関西弁コーパスは config ごとに 100 行）を無作為抽出。
- 読みが無いテキストは SudachiPy + Sudachidict-core で読みを生成。
- 日本語の文字と句読点だけの 6〜45 文字の行に絞り、空白・URL・絵文字・ASCII は除いた。
- 変換は `./dev.sh --convert --config bench/config.toml`。
- 判定は strict 完全一致。CER は文字単位の誤り率。

## データセット

| 名前 | 出所 | 内容 |
|---|---|---|
| `open2ch` | `yuiseki/open2ch-livejupiter-qa` | おーぷん2ちゃんねる なんでも実況（ジュピター）の Q&A |
| `sakuraqa` | `Mana29/SakuraQA_dataset` | 日本の若者文化・流行語・サブカルチャーの質問文 |
| `bokete` | `YANS-official/ogiri-bokete` | 大喜利サイト Bokete の回答文 |
| `niconico` | `KakologArchives/KakologArchives` | ニコニコ実況の過去ログ（`jk1/2009/20091126.nicojk`） |
| `kansai_*` | `so-5699/kansai-corpus` | 関西弁コーパスの `ita`・`kansaiben`・`jmd`・`kvjcorpus` validation |

## 結果

| データ | 正解 | Acc@1 | CER |
|---|---:|---:|---:|
| `open2ch` | 87/150 | 58.0% | 7.5% |
| `sakuraqa` | 102/150 | 68.0% | 4.5% |
| `bokete` | 72/150 | 48.0% | 10.6% |
| `niconico` | 83/150 | 55.3% | 10.8% |
| `kansai_ita` | 37/100 | 37.0% | 9.2% |
| `kansai_kansaiben` | 67/100 | 67.0% | 3.7% |
| `kansai_jmd` | 46/100 | 46.0% | 5.5% |
| `kansai_kvj_valid` | 51/100 | 51.0% | 5.5% |

## メモ

- 単純な strict 一致なので、かな・カタカナ・漢字の表記揺れだけで落ちる例が多い（`えびちゃん`/`エビちゃん`、`時`/`とき`、`事`/`こと`、`カッコつけてる`/`かっこつけてる`）。
- 読みを SudachiPy で自動生成しているため、スラングや当て字は読み自体に誤りが混じる。
- `bokete` や `niconico` は 1 文が短く文脈が無いこと、ネット独特の表記・略語が多いことから低めに出ている。
- 関西弁コーパスは `ita` と `jmd` が読み上げ文・実発話で語彙が広く、`kansaiben` は整った文なので高めに出る。
