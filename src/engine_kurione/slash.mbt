///|
/// 選んだ `/` と `.` の解釈の変換
priv struct Interpreted {
  lattice : Lattice
  ranked : Ranked
  /// 選ばなかった解釈の 1 位の変換
  others : Array[String]
  /// 綴りからは決まらない `/` と `.` を、綴りごとに日本語の区切りとみなしたか
  separated : Array[Bool]
}

///|
/// 英字の後ろの `/` や `.` を、日本語の区切りとみなす変換の減点。英単語の後ろの `・` は少ない。
/// 8 以下では `origin/main` が、12 以下では `origin/main` の途中の `mai` が `・` になり、18 以上では `pc/suma` が `・` にならない。0 では `main.go` が `main。ご` になる。
const AFTER_ENGLISH_PENALTY : Double = 15

///|
/// 変換結果を返す。`unfinished` は、打ちかけの入力かどうか。`as_japanese` なら、左文脈が英語の文でも、日本語とも読める綴りを英単語とみなさない。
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
    interpret(symbols[:end].to_owned(), []).separated
  }
  interpret(symbols, decided)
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
  let in_english = !as_japanese && continues_sentence(left)
  let rank = symbols => {
    let lattice = Lattice::new(
      self.dictionary,
      symbols,
      left~,
      unfinished~,
      in_english~,
      names=self.names,
    )
    (lattice, self.rank_lattice(lattice))
  }
  let (lattice, ranked) = rank(symbols)
  let mut lattice = lattice
  let mut ranked = ranked
  let others = []
  let separated = []
  for i, positions in ambiguous {
    // 英語の文の中では、日本語の区切りにしない
    if lattice.is_english(positions[0]) {
      separated.push(false)
      continue
    }
    let other_symbols = @path.separate(symbols, positions)
    let (other_lattice, other) = rank(other_symbols)
    let is_separator = match (decided.get(i), ranked.best(), other.best()) {
      (Some(decided), _, _) => decided
      (None, Some(path), Some(japanese)) =>
        self.is_separator(other_lattice, positions, path, japanese)
      _ => false
    }
    separated.push(is_separator)
    let unchosen = if is_separator {
      let unchosen = ranked
      symbols = other_symbols
      lattice = other_lattice
      ranked = other
      unchosen
    } else {
      other
    }
    if unchosen.best() is Some(path) {
      others.push(path.text)
    }
  }
  { lattice, ranked, others, separated, }
}

///|
/// 綴りからは決まらない `positions` を、日本語の区切りとみなすか。`path` と `japanese` は、それぞれの解釈で変換した 1 位で、`lattice` は `japanese` の語のグラフ
fn Kurione::is_separator(
  self : Kurione,
  lattice : Lattice,
  positions : Array[Int32],
  path : Path,
  japanese : Path,
) -> Bool raise @engine.EngineError {
  guard self.score(lattice, [path, japanese]) is Some([point, japanese_point]) else {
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
