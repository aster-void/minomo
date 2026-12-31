///|
/// 補完の候補の最大の数
const COMPLETIONS : Int32 = 2

///|
/// 補完する綴りの最小の長さ。2 文字以下では、該当する語が多く、目的の語がほとんど含まれない。
const COMPLETED_LETTERS : Int32 = 3

///|
/// `at` からの綴りを補う語の最大のコスト。ローマ字としても読める綴りは、日本語の一部のことが多いので、一覧で選んだ語だけを補う (`sonokais` を その kaiser にしない)。
fn max_cost(symbols : ArrayView[Char], at : Int32) -> Int32 {
  if @romaji.is_readable(symbols, at) {
    @dictionary.ENGLISH_COST
  } else {
    @int.MAX_VALUE
  }
}

///|
/// 1 位の変換 `best` の、末尾の打ちかけの英単語を補った文字列 (`私は Andr` → 私は Android)。`best` は、直前の `run` か `correct` の結果。
///
/// 一覧に無い綴りは、`best` では途中で区切られることがある (`kuber` → く BER) ので、`best` の語の境界のうち、綴りが英単語の先頭と一致する最も前の位置から補う。
/// その範囲を `best` が日本語だけで読めば (`docu` → 独・`desut` → ですt)、英単語の途中とみなさない。ただし、左文脈の英単語の続きは、日本語で読めても補う。
fn Search::completions(self : Search, best : Path) -> Array[String] {
  if self.continuations() is Some(texts) {
    return texts
  }
  let { dictionary, symbols, .. } = self
  guard dictionary.english() is Some(root) else { return [] }
  let end = symbols.length()
  let words = best.words.to_array()
  let mut start = 0
  for i, word in words {
    if end - start < COMPLETED_LETTERS {
      break
    }
    let typed = symbols[start:]
    if is_letter(typed.get(0)) &&
      !@path.is_identifier(symbols, start, end) &&
      dictionary.advance_all(
        root,
        typed.iter().map(c => c.to_ascii_lowercase()),
      )
      is Some(prefix) {
      if words[i:]
        .iter()
        .all(word => word.kind is (Japanese | Corrected | Pending)) {
        return []
      }
      let left = text(words[:i])
      // 途中に大文字のある綴り (`TypeS`・`IMPL`) は、表記の途中でもあるときだけ補う
      let has_capital = typed[1:].iter().any(c => c.is_ascii_uppercase())
      return dictionary
        .completions(prefix, COMPLETIONS, max_cost=max_cost(symbols, start))
        .iter()
        .filter(surface => {
          !has_capital || surface.has_prefix(String::from_array(typed))
        })
        .map(surface => {
          let rest = surface.to_array().iter().drop(typed.length())
          "\{left}\{@sources.as_typed(surface, [..typed, ..rest])}"
        })
        .to_array()
    }
    start = word.end
  }
  []
}
