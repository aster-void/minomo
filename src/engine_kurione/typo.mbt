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
/// 数字に続く子音は、辞書に無い単位 (`4km`) のことが多いので、直さない。笑いの `w` (`kitaw!`) も直さない。
fn corrections(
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
  let edit = (at : Int32, removed : Int32, inserted : Array[Char]) => {
    [..typed[:at], ..inserted, ..typed[at + removed:]]
  }
  for i = first
      i < first + 4 &&
     at - first + i < end &&
     letters.contains(typed[i]) &&
     !is_laughter(symbols, at - first + i)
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
/// `corrections` が `at` のために読む範囲の終わり。`is_laughter` は、`w` の並びの次まで読む。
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
  typos_end~ : Int32,
) -> Array[Path] {
  let { dictionary, symbols, columns, .. } = self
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
  if typos_end != self.typos_end {
    same = @cmp.minimum(same, @cmp.minimum(typos_end, self.typos_end))
  }
  if self.corrected.length() != typos {
    self.corrected.clear()
    self.corrected.append(Array::makei(typos, _ => []))
  }
  let start = self.corrected.fold(init=length, (start, columns) => {
    @cmp.minimum(start, unchanged(columns, same))
  })
  self.limits = limits.copy()
  self.typos_end = typos_end
  let corrections = Array::makei(length, at => {
    if at < start {
      []
    } else {
      corrections(symbols, at, typos_end)
    }
  })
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
    for at in 0..<length {
      let before = fewer[at].paths
      if at >= start {
        let paths = reached[at].prune()
        let (edges, read) = if before is [] || at >= typos_end {
          ([], at + 1)
        } else {
          let lowest = lowest_cost(before)
          corrected_edges(dictionary, symbols, at, corrections, (end, cost) => {
            lowest + cost < limits[end]
          })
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
