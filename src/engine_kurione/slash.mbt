///|
/// 選んだ `/` と `.` の解釈の変換
priv struct Interpreted {
  search : Search
  ranked : Ranked
  /// 選ばなかった解釈の 1 位の変換
  others : Array[String]
  /// `Decided` の `separated`
  separated : Array[Bool]
}

///|
/// 英字の後ろの `/` や `.` を、日本語の区切りとみなす変換の減点。英単語の後ろの `・` は少ない。
/// 8 以下では `origin/main` が、12 以下では `origin/main` の途中の `mai` が `・` になり、18 以上では `pc/suma` が `・` にならない。0 では `main.go` が `main。ご` になる。
const AFTER_ENGLISH_PENALTY : Double = 15

///|
/// 綴りからは決まらない `/` と `.` の解釈を決めた打鍵と、綴りごとに日本語の区切りとみなしたか
priv struct Decided {
  left : String
  symbols : Array[Char]
  separated : Array[Bool]
}

///|
/// 変換結果を返す。引数は `rank_symbols` と同じ。
/// 綴りからは決まらない `/` と `.` は、パスの一部と日本語の区切り (`・`・`。`) のそれぞれで変換し、1 位どうしを比べて決める。
/// 打ちかけのローマ字は、続きを打つと変わる変換になるので、それを除いた打鍵で決める。
fn Kurione::rank(
  self : Kurione,
  input : @engine.Input,
  unfinished~ : Bool,
  as_japanese~ : Bool = false,
) -> Interpreted raise @engine.EngineError {
  let { left, symbols, } = input
  let symbols = symbols.to_array()
  let interpret = (symbols, decided) => {
    self.interpret(left, symbols, decided, unfinished~, as_japanese~)
  }
  let end = symbols.length() - unsettled(symbols)
  guard unfinished else { return interpret(symbols, []) }
  let decided = if end == symbols.length() ||
    self.separators(symbols).ambiguous is [] {
    []
  } else {
    let settled = symbols[:end].to_owned()
    // 直前の打鍵で決めていることが多い
    if self.decided.left == left && self.decided.symbols == settled {
      self.decided.separated
    } else {
      interpret(settled, []).separated
    }
  }
  let interpreted = interpret(symbols, decided)
  self.decided = { left, symbols, separated: interpreted.separated, }
  interpreted
}

///|
/// 末尾の打ちかけのローマ字 (`asit` の `t`) の長さ。英単語の終わり (`test`) は含まない。
fn unsettled(symbols : ArrayView[Char]) -> Int32 {
  let word = symbols.rev_iter().take_while(c => c.is_ascii_lowercase()).count()
  if symbols.last() == Some('n') ||
    !@romaji.is_readable(symbols, symbols.length() - word) {
    return 0
  }
  symbols.rev_iter().take_while(is_consonant).count()
}

///|
fn Kurione::separators(
  self : Kurione,
  symbols : ArrayView[Char],
) -> @path.Separators {
  @path.Separators::new(symbols, is_english=word => {
    self.dictionary.is_english(word)
  })
}

///|
/// 解釈が `decided` に無い綴りは、採点して決める。
fn Kurione::interpret(
  self : Kurione,
  left : String,
  symbols : Array[Char],
  decided : Array[Bool],
  unfinished~ : Bool,
  as_japanese~ : Bool,
) -> Interpreted raise @engine.EngineError {
  let { separators, ambiguous, } = self.separators(symbols)
  let mut symbols = @path.separate(symbols, separators)
  let rank = (search, symbols) => {
    self.rank_symbols(search, left, symbols, unfinished~, as_japanese~)
  }
  // 選んだ解釈の探索と、もう一方
  let mut searches = self.searches
  let mut ranked = rank(searches.0, symbols)
  let others = []
  let separated = []
  for i, positions in ambiguous {
    // 英語の文の中では、日本語の区切りにしない
    if searches.0.is_english(positions[0]) {
      separated.push(false)
      continue
    }
    let other_symbols = @path.separate(symbols, positions)
    let other = rank(searches.1, other_symbols)
    let is_separator = match (decided.get(i), ranked.best(), other.best()) {
      (Some(decided), _, _) => decided
      (None, Some(path), Some(japanese)) =>
        self.is_separator(searches.1, positions, path, japanese)
      _ => false
    }
    separated.push(is_separator)
    let unchosen = if is_separator {
      let unchosen = ranked
      symbols = other_symbols
      ranked = other
      searches = (searches.1, searches.0)
      unchosen
    } else {
      other
    }
    if unchosen.best() is Some(path) {
      others.push(path.text)
    }
  }
  { search: searches.0, ranked, others, separated, }
}

///|
/// 綴りからは決まらない `positions` を、日本語の区切りとみなすか。`path` と `japanese` は、それぞれの解釈で変換した 1 位で、`search` は `japanese` の探索
fn Kurione::is_separator(
  self : Kurione,
  search : Search,
  positions : Array[Int32],
  path : Path,
  japanese : Path,
) -> Bool raise @engine.EngineError {
  guard self.score(search, [path, japanese]) is Some([point, japanese_point]) else {
    return false
  }
  let words = japanese.words.to_array()
  let is_after_english = words
    .mapi((i, word) => {
      i > 0 &&
      positions.contains(word.end - 1) &&
      is_letter(words[i - 1].token.surface.iter().last())
    })
    .contains(true)
  let penalty = if is_after_english { AFTER_ENGLISH_PENALTY } else { 0 }
  japanese_point - penalty > point
}
