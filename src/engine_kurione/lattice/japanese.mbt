///|
/// 使う人が少ない綴り (`ca`) で読む、かな 1 つのコスト。
/// 2500 以下では、文の中の `cafe`・`camera` がカタカナになる。上げるほど、この綴りで打つ人の変換が英単語になる。
const RARE_SPELLING_COST : Int32 = 4000

///|
/// 濁点・半濁点・小書きの付け忘れを補った、かな 1 つのコスト。
/// `FIRST_MODIFIED_COST` を使わず、小書きを 1 つ 4000・濁音を 3500 にすると、小書きをすべて落とした 332 文の正解が 280 → 269 文、濁点も 15% 落とした 377 文の正解が 298 → 263 文に減る。
const MODIFIED_COST : Int32 = 1000

///|
pub fn spelling_cost(unit : @romaji.Kana) -> Int32 {
  if unit.is_rare {
    RARE_SPELLING_COST
  } else {
    0
  }
}

///|
/// 位置 `at` から始まる、辞書の日本語の語
pub struct Japanese {
  edges : Array[Edge]
  /// 記号列の末尾まで続く語 (打ちかけの語を含む) の、最小のコスト
  lowest : Int32
  /// `Found` の `read`
  read : Int32
}

///|
fn Japanese::look_up(
  dictionary : @dictionary.Dictionary,
  symbols : ArrayView[Char],
  at : Int32,
) -> Japanese {
  let edges = []
  let mut read = at
  let mut lowest = @int.MAX_VALUE
  // 最後の 2 つは、綴りと補った濁点・半濁点・小書きのコスト・それを補ったかどうか
  let stack = [(at, dictionary.japanese(), "", [], 0, false)]
  while stack.pop()
        is Some((position, prefix, reading, ends, spelling, is_modified)) {
    read = @cmp.maximum(read, position + @romaji.LOOKAHEAD)
    for token in dictionary.tokens(prefix) {
      let token = { ..token, cost: token.cost + spelling, }
      let kind = if is_modified { Modified } else { Japanese }
      edges.push({ end: position, token, reading, kind, ends, })
    }
    if position > at &&
      (position == symbols.length() || @romaji.is_pending(symbols, position)) &&
      dictionary.lowest_cost(prefix) is Some(cost) {
      lowest = @cmp.minimum(lowest, cost + spelling)
    }
    if position < symbols.length() {
      let push = (length, kana : String, cost, is_modified) => {
        if dictionary.advance_all(prefix, kana.iter()) is Some(next) {
          let end = position + length
          let spelling = spelling + cost
          let ends = [..ends, end]
          stack.push((end, next, reading + kana, ends, spelling, is_modified))
        }
      }
      for unit in @romaji.units(symbols, position) {
        push(unit.length, unit.kana, spelling_cost(unit), is_modified)
      }
      for kana in @romaji.modified(symbols[position]) {
        push(1, kana.to_string(), MODIFIED_COST, true)
      }
      // 名前の中の区切り (`ミ＝ゴ`)。`a=b` を日本語として読めるとみなさないように、`units` には含めない
      if symbols[position] == '=' {
        push(1, "=", 0, is_modified)
      }
    }
  }
  { edges, lowest, read, }
}
