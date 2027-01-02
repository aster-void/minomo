///|
/// Mozc・Meltype・Mozc-UT・SCOWL・simple-icons・nixpkgs・e2k の辞書と dictionary/ の一覧から、Minomo が実行時に読む辞書を作る。
fn main {
  try {
    guard @env.args() is [_, sources, lists, out] else {
      fail(
        "usage: build_dictionary <dictionary/scripts/sources.sh の出力> <dictionary> <出力>",
      )
    }
    let parts = @mozc.parts(text("\{sources}/mozc/id.def"))
    let words = []
    for i in 0..<10 {
      words.append(@mozc.words(text("\{sources}/mozc/dictionary0\{i}.txt")))
    }
    let meltype = @meltype.parse(text("\{sources}/meltype.txt"), parts)
    // 同じ語が複数の辞書にあれば、先の辞書のコストを使う
    let known = Set::from_iter(
      words.iter().map(w => (w.reading, w.token.surface)),
    )
    let mozc_ut = @mozc_ut.words(text("\{sources}/mozc-ut.txt"), parts)
    for source in [meltype.words, mozc_ut] {
      for word in source {
        if known.insert_and_check((word.reading, word.token.surface)) {
          words.push(word)
        }
      }
    }
    // Mozc に同じ読みと表記の語があっても、品詞が違う (`ばい` は名詞だけがある)
    for name in ["dialect", "notation", "memes", "colloquial"] {
      words.append(@lists.words(text("\{lists}/\{name}.txt"), parts))
    }
    words.append(@lists.in_kana(text("\{lists}/kana.txt"), words))
    let listed = ["words", "names", "acronyms"]
      .map(name => @tsv.lines(text("\{lists}/english/\{name}.txt")))
      .flatten()
    let english = [..listed, ..unlisted(meltype.english, listed)]
    let scowl = @tsv.lines(text("\{sources}/scowl.txt"))
    let names = @tsv.lines(text("\{sources}/names.txt"))
    let informal = @tsv.lines(text("\{lists}/english/informal.txt"))
    // 普通の英単語だけの名前 (`Open Access`) は、語の並びと区別できないので、使う名前を dictionary/english/names.txt で選ぶ
    let lowercase = Set::from_iter(scowl.iter())
    let phrases = names.filter(name => {
      name.contains(" ") &&
      !name
      .split(" ")
      .all(word => lowercase.contains(word.to_owned().to_lower()))
    })
    let is_mixed = (word : String) => {
      !word.contains(" ") && !@dictionary.is_like_romaji(word)
    }
let converters = @enabled.convert_middlewares(
      @config.Config::default().format,
    )
    @unix.write_file(
      out,
      @dictionary.build(
        {
          words,
          connections: @mozc.connections(
            text("\{sources}/mozc/connection_single_column.txt"),
          ),
          parts,
          english,
          common_english: scowl.filter(is_mixed),
          names: [
            ..names.filter(is_mixed),
            // かなとしても読める語 (`tho`・`ive`) と短い語 (`im`) は、空白で区切った打鍵だけに使う
            ..informal.filter(word => {
              word.length() >= 3 && !@romaji.is_kana(word.to_array())
            }),
          ],
          phrases,
          lowercase_english: [..scowl, ..informal],
          loanwords: @e2k.loanwords(text("\{sources}/e2k.jsonl")),
          excluded: @lists.excluded(text("\{lists}/excluded-readings.tsv")),
          dialect_parts: @lists.dialect_parts(
            text("\{lists}/dialect-parts.tsv"),
            parts,
          ),
          collocations: @lists.collocations(
            text("\{lists}/collocations.txt"),
          ),
        },
        symbols => try! @plugins.preprocess(converters, symbols),
      ),
    )
  } catch {
    error => abort("build_dictionary: \{Repr(error)}")
  }
}

///|
fn text(path : String) -> String raise {
  @utf8.decode(@unix.read_file(path))
}

///|
/// Meltype の英単語 `english` のうち、dictionary/ の一覧 `listed` に無い語。大文字と小文字だけが違う語 (`art` と `ART`) は、一覧の表記を使う。
/// 表記が同じ語が一覧にあれば、一覧の語が要らないので失敗する。
fn unlisted(
  english : Array[String],
  listed : Array[String],
) -> Array[String] raise {
  let spellings = Map::from_iter(
    listed.iter().map(word => (word.to_lower(), word)),
  )
  // `McDonald's` があれば、`mcdonalds` は取り込まない
  let shortened = Set::from_iter(
    [..listed, ..english]
    .iter()
    .filter(word => word.contains("'"))
    .map(word => word.to_lower().replace_all(old="'", new="")),
  )
  english.filter(word => {
    if shortened.contains(word.to_lower()) {
      return false
    }
    match spellings.get(word.to_lower()) {
      None => true
      Some(other) if other != word => false
      Some(_) => fail("Meltype の辞書にある英単語: \{word}")
    }
  })
}
