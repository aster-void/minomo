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
      words.append(@dialect.words(text("\{lists}/\{name}.txt"), parts))
    }
    words.append(@dialect.in_kana(text("\{lists}/kana.txt"), words))
    let english = []
    for name in ["words", "names", "acronyms"] {
      english.append(list(text("\{lists}/english/\{name}.txt")))
    }
    // 大文字と小文字だけが違う語 (`art` と `ART`) は、dictionary/ の表記を使う
    let listed : Map[String, String] = Map([])
    for word in english {
      listed[word.to_lower()] = word
    }
    // `McDonald's` があれば、Meltype の `mcdonalds` は取り込まない
    let shortened = Set::from_iter(
      [..english, ..meltype.english]
      .iter()
      .filter(word => word.contains("'"))
      .map(word => word.to_lower().replace_all(old="'", new="")),
    )
    for word in meltype.english {
      if shortened.contains(word.to_lower()) {
        continue
      }
      match listed.get(word.to_lower()) {
        None => english.push(word)
        Some(other) if other != word => ()
        Some(_) => fail("Meltype の辞書にある英単語: \{word}")
      }
    }
    let scowl = list(text("\{sources}/scowl.txt"))
    let names = list(text("\{sources}/names.txt"))
    let informal = list(text("\{lists}/english/informal.txt"))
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
    let excluded = []
    for line in list(text("\{lists}/excluded-readings.tsv")) {
      guard line.split_once("\t") is Some((reading, surface)) else {
        fail("excluded-readings.tsv: \{line}")
      }
      excluded.push((reading.to_owned(), surface.to_owned()))
    }
    let dialect_parts = []
    for line in list(text("\{lists}/dialect-parts.tsv")) {
      guard line.split_once("\t") is Some((dialect, standard)) &&
        parts.get(dialect.to_owned()) is Some(dialect) &&
        parts.get(standard.to_owned()) is Some(standard) else {
        fail("dialect-parts.tsv: \{line}")
      }
      dialect_parts.push((dialect, standard))
    }
    let plugins = @enabled.plugins(@config.Config::default().format, is_english=_ => {
      false
    })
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
          excluded,
          dialect_parts,
        },
        symbols => {
          (try! @plugins.preprocess(plugins, symbols)).unwrap_or(symbols)
        },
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
/// dictionary/ の一覧の、空行と注釈を除いた行
fn list(text : String) -> Array[String] {
  text
  .split("\n")
  .filter(line => line != "" && !line.has_prefix("#"))
  .map(line => line.to_owned())
  .to_array()
}
