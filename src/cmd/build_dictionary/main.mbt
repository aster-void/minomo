///|
/// Mozc・Meltype・Mozc-UT・SCOWL・simple-icons・nixpkgs・e2k の辞書と dictionary/ の一覧から、Minomo が実行時に読む辞書を作る。
fn main {
  try {
    guard @env.args()
      is [_, mozc, mozc_ut, scowl, names, e2k, lists, out, .. meltype] &&
      meltype is [_, ..] else {
      fail(
        "usage: build_dictionary <Mozc の data/dictionary_oss> <dictionary/scripts/mozc-ut.sh の出力> <dictionary/scripts/scowl.sh の出力> <dictionary/scripts/names.sh の出力> <e2k の katakana_dict.jsonl> <dictionary> <出力> <Meltype の dictionaries/words/*.txt>",
      )
    }
    let parts = @mozc.parts(text("\{mozc}/id.def"))
    let words = []
    for i in 0..<10 {
      words.append(@mozc.words(text("\{mozc}/dictionary0\{i}.txt")))
    }
    let files = []
    for path in meltype {
      files.push(text(path))
    }
    let meltype = @meltype.parse(files, parts)
    // 同じ語が複数の辞書にあれば、先の辞書のコストを使う
    let known = Set::from_iter(
      words.iter().map(w => (w.reading, w.token.surface)),
    )
    for source in [meltype.words, @mozc_ut.words(text(mozc_ut), parts)] {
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
    let scowl = list(text(scowl))
    let names = list(text(names))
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
    let plugins = @enabled.plugins(
      {
        platform: @unix.platform(),
        config: @config.Config::default(),
        config_error: None,
      },
      is_english=_ => false,
    )
    @unix.write_file(
      out,
      @dictionary.build(
        {
          words,
          connections: @mozc.connections(
            text("\{mozc}/connection_single_column.txt"),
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
          loanwords: @e2k.loanwords(text(e2k)),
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
