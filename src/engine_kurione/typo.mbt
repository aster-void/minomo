///|
/// 打ち間違い 1 か所のコスト (-500 log 確率)。タイピング調査の、1 打鍵あたりの割合から決めた。
/// 余計な字は 1.1%、抜けは 0.6%、別の字は 0.5%、隣との入れ替わりは 0.06%。余計な字と別の字は、どの字を打つかの分だけ高い。
const EXTRA_COST : Int32 = 3500

///|
const MISSING_COST : Int32 = 2500

///|
const WRONG_COST : Int32 = 4000

///|
const SWAPPED_COST : Int32 = 3750

///|
/// ローマ字の綴りに使う字。打ち間違いとして補うのも直すのも、この字だけ。
let letters : ReadOnlyArray[Char] = [
  'a', 'b', 'c', 'd', 'e', 'f', 'g', 'h', 'i', 'j', 'k', 'l', 'm', 'n', 'o', 'p',
  'q', 'r', 's', 't', 'u', 'v', 'w', 'x', 'y', 'z', '-',
]

///|
/// 打ち間違いを 1 か所直した、かなの解釈
priv struct Correction {
  /// 進む記号の数。かなの綴りが丸ごと抜けていれば 0
  length : Int32
  kana : String
  cost : Int32
}

///|
fn is_consonant(c : Char) -> Bool {
  letters.contains(c) && !(c is ('a' | 'i' | 'u' | 'e' | 'o'))
}

///|
/// `at` の `w` が、後ろに英字が続かない `w` の並びの 1 つか
fn is_laughter(symbols : ArrayView[Char], at : Int32) -> Bool {
  let mut end = at
  while symbols.get(end) is Some('w') {
    end += 1
  }
  end > at && !is_letter(symbols.get(end))
}

///|
/// 区間の中の、日本語と英単語の打ち間違いを直す範囲の終わり。英単語だけの区間では、どちらも区間の始まり。
fn Chunk::typos_ends(
  self : Chunk,
  symbols : ArrayView[Char],
  unfinished~ : Bool,
) -> (Int32, Int32) {
  let { start, end, .. } = self
  if self.english is Some(_) {
    return (start, start)
  }
  let symbols = symbols[start:end]
  let typos_end = typos_end(symbols, unfinished~)
  // 打ち終えた英単語 (`githb`) は、子音で終わることが多い
  let english_end = if unfinished || @romaji.is_pending(symbols, typos_end) {
    typos_end
  } else {
    symbols.length()
  }
  (start + typos_end, start + english_end)
}

///|
/// 打ち間違いを直してよい範囲の終わり。末尾の子音は、打ちかけか、笑いの `w` なので直さない。
/// 1 打鍵だけの入力は、1 か所違いの語が多すぎるので直さない (`a` → が・な・は)。
/// `unfinished` なら、最後のかなも、続きの打鍵で解釈が変わるので直さない。直すと、表示が打鍵のたびに変わる (`junba` → 準備、`kar` → お AR)。
fn typos_end(symbols : ArrayView[Char], unfinished~ : Bool) -> Int32 {
  if symbols.length() == 1 {
    return 0
  }
  let mut end = symbols.length()
  while end > 0 && is_consonant(symbols[end - 1]) {
    end -= 1
  }
  if unfinished && end > 0 && letters.contains(symbols[end - 1]) {
    end -= 1
    while end > 0 && is_consonant(symbols[end - 1]) {
      end -= 1
    }
  }
  end
}

///|
/// 記号列の `at` 文字目から始まるかなを、`end` より前の打ち間違いを 1 か所直して解釈したものすべて。
/// 数字に続く子音は、辞書に無い単位 (`4km`) のことが多いので、直さない。数字の前の子音 (`v3`)、笑いの `w` (`kitaw!`)、記号に挟まれた 1 文字 (`p/`) も直さない。
fn kana_corrections(
  symbols : ArrayView[Char],
  at : Int32,
  end : Int32,
) -> Array[Correction] {
  let mut before = at
  while before > 0 && is_consonant(symbols[before - 1]) {
    before -= 1
  }
  if before > 0 && symbols[before - 1].is_ascii_digit() {
    return []
  }
  // `units` は、直前の 1 文字と、最長の綴りの続きまでを見る
  let first = if at > 0 { 1 } else { 0 }
  let typed = symbols[at - first:@cmp.minimum(symbols.length(), at + 7)]
  let found : Map[(Int32, String), Int32] = Map([])
  // `last` は直した字の位置、`dropped` は直して減った字の数
  let add = (fixed : Array[Char], last : Int32, dropped : Int32, cost : Int32) => {
    if first < fixed.length() {
      for unit in @romaji.units(fixed, first) {
        let key = (unit.length + dropped, unit.kana)
        if !unit.is_rare &&
          first + unit.length > last &&
          found.get(key).map_or(true, known => cost < known) {
          found[key] = cost
        }
      }
    }
  }
  let is_correct = i => {
    let next = symbols.get(i + 1)
    is_laughter(symbols, i) ||
    (is_consonant(symbols[i]) && next.map_or(false, c => c.is_ascii_digit())) ||
    (!is_letter(symbols.get(i - 1)) && next is Some(c) && !letters.contains(c))
  }
  let edit = (at : Int32, removed : Int32, inserted : Array[Char]) => {
    [..typed[:at], ..inserted, ..typed[at + removed:]]
  }
  for i = first
      i < first + 4 &&
     at - first + i < end &&
     letters.contains(typed[i]) &&
     !is_correct(at - first + i)
      i = i + 1 {
    add(edit(i, 1, []), i, 1, EXTRA_COST)
    if at - first + i + 1 < end && letters.contains(typed[i + 1]) {
      add(edit(i, 2, [typed[i + 1], typed[i]]), i + 1, 0, SWAPPED_COST)
    }
    for letter in letters {
      add(edit(i, 0, [letter]), i, -1, MISSING_COST)
      add(edit(i, 1, [letter]), i, 0, WRONG_COST)
    }
  }
  found
  .to_array()
  .map(entry => {
    let ((length, kana), cost) = entry
    { length, kana, cost, }
  })
}

///|
/// `kana_corrections` が `at` のために読む範囲の終わり。`is_laughter` は、`w` の並びの次まで読む。
fn corrections_read(symbols : ArrayView[Char], at : Int32) -> Int32 {
  let mut read = at + 7
  while symbols.get(read - 1) is Some('w') {
    read += 1
  }
  read
}

///|
/// `at` から始まり、打ち間違いを 1 か所直した、日本語の語すべてと、そのために読んだ範囲の終わり。`corrections` は、記号列の位置ごとの解釈。
/// 終わりの位置とコストが `worth` を満たさない語は含めない。
fn corrected_edges(
  dictionary : @dictionary.Dictionary,
  symbols : ArrayView[Char],
  at : Int32,
  corrections : ArrayView[Array[Correction]],
  worth : (Int32, Int32) -> Bool,
) -> (Array[Edge], Int32) {
  let edges = []
  let mut read = at
  // 最後の 2 つは、綴りと直した打ち間違いのコスト・直したかどうか
  let stack = [(at, dictionary.japanese(), "", [], 0, false)]
  while stack.pop()
        is Some((position, prefix, reading, ends, typed_cost, is_corrected)) {
    read = @cmp.maximum(read, corrections_read(symbols, position))
    // 打鍵を 1 つも使わない語は作らない
    if is_corrected && position > at && worth(position, typed_cost) {
      for token in dictionary.tokens(prefix) {
        let cost = token.cost + typed_cost
        if worth(position, cost) {
          edges.push({
            end: position,
            token: { ..token, cost, },
            reading,
            kind: Corrected,
            ends,
          })
        }
      }
    }
    if position == symbols.length() {
      continue
    }
    let advance = (length, kana, cost, is_corrected) => {
      if advance_all(dictionary, prefix, kana) is Some(next) {
        let end = position + length
        // 綴りが丸ごと抜けたかなは、打鍵が無いので、次のかなと一緒に消す
        let ends = if length == 0 { ends } else { [..ends, end] }
        let cost = typed_cost + cost
        stack.push((end, next, reading + kana, ends, cost, is_corrected))
      }
    }
    for unit in @romaji.units(symbols, position) {
      advance(unit.length, unit.kana, spelling_cost(unit), is_corrected)
    }
    if !is_corrected {
      for correction in corrections[position] {
        advance(correction.length, correction.kana, correction.cost, true)
      }
    }
  }
  (edges, read)
}

///|
/// 打ち間違いを `typos` か所まで直した変換を、コストの低い順に最大 `limit` 個返す。`typed` は、打鍵のとおりの変換 (`run` の結果)。
///
/// 直した変換は、打鍵のとおりの変換を押し出さないように、分けて探す。語をつなぐたびに、打鍵のとおりの変換より低コストの
/// ものだけを残すので、正しい打鍵ではほとんど残らず、時間もかからない。
fn Search::correct(
  self : Search,
  typed : Array[Path],
  limit : Int32,
  typos~ : Int32,
) -> Array[Path] {
  let { dictionary, symbols, chunks, columns, unfinished, .. } = self
  let length = symbols.length()
  // 位置ごとの、打鍵のとおりの変換の最小のコスト。
  // かなの綴りの途中では高くなるので、後ろの位置のコストも超えないようにする
  let limits = Array::make(length + 1, self.lowest)
  for at = length - 1; at >= 0; at = at - 1 {
    limits[at] = @cmp.minimum(lowest_cost(columns[at].paths), limits[at + 1])
  }
  // 前回と同じ範囲だけを読んだ位置の途中結果を、`run` と同じように引き継ぐ
  let mut same = 0
  while limits.get(same) is Some(limit) && self.limits.get(same) == Some(limit) {
    same += 1
  }
  let ends = chunks.map(chunk => chunk.typos_ends(symbols, unfinished~))
  for pair in ends.iter().zip(self.typos_ends.iter()) {
    let ((typos, english), (last_typos, last_english)) = pair
    for ends in [(typos, last_typos), (english, last_english)] {
      if ends.0 != ends.1 {
        same = @cmp.minimum(same, @cmp.minimum(ends.0, ends.1))
      }
    }
  }
  if self.corrected.length() != typos {
    self.corrected.clear()
    self.corrected.append(Array::makei(typos, _ => []))
  }
  let start = self.corrected.fold(init=length, (start, columns) => {
    @cmp.minimum(start, unchanged(columns, same))
  })
  self.limits = limits.copy()
  self.typos_ends = ends
  let corrections = Array::makei(length, _ => [])
  for i, chunk in chunks {
    for at in @cmp.maximum(chunk.start, start)..<ends[i].0 {
      corrections[at] = kana_corrections(symbols[:chunk.end], at, ends[i].0)
    }
  }
  // `start` より前は、引き継いだ途中結果に含まれる
  let join_limits = limits.mapi((at, limit) => {
    if at < start {
      @int.MIN_VALUE
    } else {
      limit
    }
  })
  let corrected = []
  let mut fewer = columns
  for found in self.corrected {
    found.truncate(start)
    let reached = Reached::all(length)
    let mut chunk = 0
    for at in 0..<length {
      if at > chunks[chunk].end {
        chunk += 1
      }
      let end = chunks[chunk].end
      let english_end = ends[chunk].1
      let before = fewer[at].paths
      if at >= start {
        let paths = reached[at].prune()
        let (edges, read) = if before is [] || at >= english_end {
          ([], at + 1)
        } else {
          let lowest = lowest_cost(before)
          let symbols = symbols[:end]
          let worth = (end, cost) => lowest + cost < limits[end]
          let (japanese, read) = corrected_edges(
            dictionary, symbols, at, corrections, worth,
          )
          let (english, english_read) = corrected_english(
            dictionary,
            symbols,
            at,
            english_end,
            // 続きを打つと別の語になるので、直すと表示が打鍵のたびに変わる (`inter` → winter)
            (end, cost) => {
              (!unfinished || end <= english_end) && worth(end, cost)
            },
            names=self.names,
          )
          let read = @cmp.maximum(read, english_read)
          // 空白で終わる区間の終わりは、続きを打っても変わらない
          let read = if end < length {
            @cmp.minimum(read, end + 1)
          } else {
            read
          }
          ([..japanese, ..english], read)
        }
        found.push({ paths, edges, read, })
      }
      let { paths, edges, .. } = found[at]
      self.join(at, paths, columns[at].edges, join_limits, reached)
      self.join(at, before, edges, join_limits, reached)
    }
    corrected.append(reached[length].paths().to_array())
    fewer = found
  }
  corrected.retain(path => !typed.iter().any(t => t.text == path.text))
  connect(dictionary, corrected.iter(), @dictionary.boundary, limit).filter(path => {
    path.cost < typed[0].cost
  })
}

///|
fn lowest_cost(paths : Array[Path]) -> Int32 {
  paths.fold(init=@int.MAX_VALUE, (cost, path) => @cmp.minimum(cost, path.cost))
}

///|
/// 打ち間違いを直す英単語の、最小の長さ。
/// IME Bench の英混打ち間違い 296 問の正解は、3 で 182 問、4 で 177 問、5 で 154 問。一覧に無い固有名詞を含む 904 文のうち変換が変わる文は、3 で 124、4 で 85、5 で 61。
const CORRECTED_ENGLISH_LETTERS : Int32 = 4

///|
/// `at` から始まり、`typos_end` より前の打ち間違いを 1 か所直した、英単語すべてと、そのために読んだ範囲の終わり。
/// 打鍵のとおりで英単語になる綴りと、大文字か数字を含む綴り (`Fireship`・`x264`) は直さない。一覧に無い名前 (`sshd`) を、綴りが近いだけの名前にもしない。
/// 終わりの位置とコストが `worth` を満たさない語は含めない。`names` は、英単語を辞書の表記にするか。
fn corrected_english(
  dictionary : @dictionary.Dictionary,
  symbols : ArrayView[Char],
  at : Int32,
  typos_end : Int32,
  worth : (Int32, Int32) -> Bool,
  names~ : Bool,
) -> (Array[Edge], Int32) {
  let is_lowercase = i => symbols.get(i) is Some('a'..<='z')
  let mut read = at + 1
  let is_name = i => {
    symbols.get(i) is Some(c) && (c.is_ascii_digit() || c.is_ascii_uppercase())
  }
  guard !is_name(at - 1) && dictionary.english() is Some(root) else {
    return ([], read)
  }
  // 終わりの位置・表記・品詞ごとの、最小のコストの語
  let found : Map[(Int32, String, @dictionary.PartOfSpeech), Edge] = Map([])
  // 位置・見出し・直した綴り・直した打ち間違いのコスト・直したかどうか
  let stack = [(at, root, "", 0, false)]
  while stack.pop() is Some((position, prefix, spelling, typo, is_corrected)) {
    read = @cmp.maximum(read, position + 2)
    if is_corrected &&
      spelling.length() >= CORRECTED_ENGLISH_LETTERS &&
      !dictionary.is_english(String::from_array(symbols[at:position])) &&
      !dictionary.is_name(spelling) &&
      !is_name(position) &&
      !@path.is_identifier(symbols, at, position) {
      for token in dictionary.tokens(prefix) {
        let cost = token.cost + typo
        let surface = if names { token.surface } else { spelling }
        let key = (position, surface, token.left)
        if worth(position, cost) &&
          found.get(key).map_or(true, known => cost < known.token.cost) {
          found[key] = {
            ..english(at, position, surface, token.left, cost),
            kind: CorrectedEnglish,
          }
        }
      }
    }
    guard is_lowercase(position) else { continue }
    let c = symbols[position]
    if dictionary.advance(prefix, c) is Some(next) {
      stack.push((position + 1, next, "\{spelling}\{c}", typo, is_corrected))
    }
    let push = (end, prefix, spelling, cost) => {
      stack.push((end, prefix, spelling, typo + cost, true))
    }
    let is_after_word = !(dictionary.tokens(prefix) is [])
    // 英単語に続く末尾の 1 文字は、打ちかけのかなのことが多い (`designw`)
    if !is_corrected &&
      position < typos_end &&
      !(is_after_word && position + 1 == symbols.length()) {
      // 複数形の `s` は、余計な字ではない
      if !(is_after_word && c == 's') {
        push(position + 1, prefix, spelling, EXTRA_COST)
      }
      if position + 1 < typos_end && is_lowercase(position + 1) {
        let first = symbols[position + 1]
        if dictionary.advance(prefix, first) is Some(next) &&
          dictionary.advance(next, c) is Some(next) {
          push(position + 2, next, "\{spelling}\{first}\{c}", SWAPPED_COST)
        }
      }
      for letter in letters {
        if letter != '-' &&
          letter != c &&
          dictionary.advance(prefix, letter) is Some(next) {
          let spelling = "\{spelling}\{letter}"
          push(position + 1, next, spelling, WRONG_COST)
          push(position, next, spelling, MISSING_COST)
        }
      }
    }
  }
  (found.values().to_array(), read)
}
