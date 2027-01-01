# 語を足す場所

| 語 | 場所 |
|---|---|
| 日本語の名詞 | [Meltype の `dictionaries/words/`](https://github.com/meltype/Meltype/tree/main/dictionaries/words)。`flake.nix` と `packaging/minomo.spec` の Meltype のコミットを更新する |
| 方言の語尾や言い回し (`〜ばい`・`でら`)・嘘関西弁 (`もろても`) | `dialect.txt` |
| Mozc の辞書にある方言の語 (`へん`・`とる`・`とく`) が、標準語の別の区切りに負けるとき | `dialect-parts.tsv` に、品詞の対応を書く。語ごとのコストは変えない |
| 漢字の表記があり、活用形・派生語も含めてかなで書くことが多い語 (`がんばる`・`かわいい`) | `kana.txt` |
| 口語の語と、漢字表現はあるがひらがな・ひらがなまたはカタカナ・カタカナで書くことが多い表記 (`けっこう`・`ウソ`・`おつかれさま`) | `colloquial.txt` |
| Mozc の辞書に表記か品詞が無い語 (`帰った後で` の `後`)・数詞 | `notation.txt` |
| 近くの語との共起 (`草を刈る`・`橋を渡る`) で同音異義語を選ぶとき | `collocations.txt` に、前の語・次の語の表記の先頭・引くコストを書く |
| 文の中でも使うネットスラング (`特定班`・`エモい`) | `memes.txt` |
| 入力全体が一致したときだけ使うネットミーム (`おっ、そうだな`) と相づち (`おん`) | `src/plugins/memes/memes.tsv` |
| 絵文字の読み | `src/plugins/emoji/extra.tsv`。機械変換した読みの誤りは `yomi.tsv`。どちらも `uv run --script src/plugins/emoji/build.py` で `emoji.tsv` に反映する |
| 英字のまま出力する語 | `english/` |

- Meltype から取り込まないもの: 動詞・形容詞、略称の読み (`SHORTENED`)・誤読 (`MISSPELLED`)・`VARIANT`、Mozc の辞書にある読みと表記の組
- 同じ読みの普通の語があるネットスラング (`エンカ`) は、`memes.txt` と `memes.tsv` の両方に書く。単独で打ったときに優先される

調査で分かった未対応の制限（活用展開・方言の音変化・Zenz の同音異義語など）は [docs/known-limitations.md](../docs/known-limitations.md) にある。

## `english/`

- `names.txt`: 製品・サービス・企業・言語・コマンドの名前 (`GitHub`・`npm`)。空白を含む名前 (`Claude Code`) は、空白を省いた打鍵 (`claudecode`) でも出力する
- `acronyms.txt`: 名前以外の略語 (`API`・`SaaS`)
- `words.txt`: 名前でも略語でもない語 (`commit`・`meeting`)
- `informal.txt`: アポストロフィを省いた短縮形 (`dont`) と、チャットの略語 (`thx`)。打ち間違いを直した先にはしない。かなとしても読める語 (`tho`) と 2 文字の語は、日本語の打鍵に混ぜず、空白で区切った打鍵だけに使う

Meltype の綴り (`SPELLING`) と、SCOWL の約 8 万語、simple-icons と nixpkgs の約 9 千の名前も取り込むので、書くのは次の語だけ。

- Meltype に無い語、ローマ字としても読める語、大文字・小文字を Meltype と変える語
- SCOWL・simple-icons・nixpkgs にあっても、よく使う語か、日本語になってしまう語。この 3 つの語は、`english/` の語よりコストが高い

ローマ字としても読める 2〜4 文字の語のうち、日本語の文に英字で書くことがほとんど無い語 (`bar`・`my`) や、よく使う日本語と同じ綴りの語 (`demo` = でも、`site` = して) は、日本語の変換を妨げるので書かない。
simple-icons の空白を含む名前のうち、普通の英単語だけのもの (`Open Access`) は、普通の語の並びと区別できないので取り込まない。よく使う名前 (`Google Maps`) は `names.txt` に書く。
SCOWL にもある名前 (`Notion`) は、英単語の隣では打鍵のまま出力する。空白を含む名前は、英単語の隣でも一覧の表記になるので、普通の語の並びとして使う名前は書かない。
大文字で始まる綴り・変数名 (`foo_bar`・`camelCase`)・ローマ字として読めない、数字の前の綴り (`v3`・`utf8`) は、書かなくても英字のまま出力する。
