///|
/// 左文脈の末尾の英字の並び。打鍵が、確定した英単語の続きか (`Andr` の後の `oid`) を決める。
fn trailing_letters(left : String) -> Array[Char] {
  let letters = left
    .rev_iter()
    .take_while(c => is_letter(Some(c)))
    .map(c => c.to_ascii_lowercase())
    .to_array()
  letters.rev_in_place()
  letters
}

///|
/// 左文脈の末尾の綴り `head` が、打ち終えた英単語か。製品名・パッケージ名だけの綴り (`impl`) は、打ちかけの英単語のことが多いので含まない。
fn is_finished(
  dictionary : @dictionary.Dictionary,
  head : ArrayView[Char],
) -> Bool {
  let word = String::from_array(head)
  dictionary.is_english(word) && !dictionary.is_name(word)
}

///|
/// 後ろの打鍵とつなげるとかなの綴りになる位置を、英単語の続きの終わりとみなす最小の長さ (`impl` の後の `ement|suru`・`Andr` の後の `oid|de`)
const SPLITTING_LETTERS : Int32 = 3

///|
/// `head` とつなげて 1 つの英単語になる、`symbols` の先頭の綴りの終わりすべて。
/// `SPLITTING_LETTERS` より短い綴りと、`head` だけで英単語になるときの綴りは、かなの綴りの途中では終わらない (`min` の後の `erabu` を `er` と `abu` に、`for` の後の `mata` を `mat` と `a` に区切らない)。
fn continued_ends(
  dictionary : @dictionary.Dictionary,
  head : ArrayView[Char],
  symbols : ArrayView[Char],
) -> Array[Int32] {
  let ends = []
  if head is [] {
    return ends
  }
  let is_word = is_finished(dictionary, head)
  for root in [dictionary.english(), dictionary.common_english()] {
    let mut prefix = root.bind(root => dictionary.advance_all(root, head.iter()))
    for end = 0; prefix is Some(p); end = end + 1 {
      if end > 0 &&
        !ends.contains(end) &&
        !(dictionary.tokens(p) is []) &&
        !((is_word || end < SPLITTING_LETTERS) &&
        @romaji.splits_kana(symbols, end)) {
        ends.push(end)
      }
      prefix = if is_letter(symbols.get(end)) {
        dictionary.advance(p, symbols[end].to_ascii_lowercase())
      } else {
        None
      }
    }
  }
  ends
}

///|
/// 記号列の先頭から始まる語 `edges` を、左文脈の英単語の続き (`Git` の後の `hub`) が必ず優先されるようにしたもの。
/// かなとして読める綴りは、助詞 (`printer` の後の `no`) のことが多いので、優先しない。
fn prefer_continuation(
  dictionary : @dictionary.Dictionary,
  left : String,
  symbols : ArrayView[Char],
  edges : Array[Edge],
) -> Array[Edge] {
  let words = continued_ends(dictionary, trailing_letters(left), symbols)
    .iter()
    .filter(end => !@romaji.is_kana(symbols[:end]))
    .map(end => {
      let word = literal(dictionary, symbols, 0, end)
      { ..word, token: { ..word.token, cost: 0, }, }
    })
    .to_array()
  if words is [] {
    return edges
  }
  let others = edges.map(edge => {
    let cost = edge.token.cost + @lattice.SPLIT_ENGLISH_COST
    { ..edge, token: { ..edge.token, cost, }, }
  })
  [..words, ..others]
}

///|
/// 記号列の全体が、左文脈の英単語の続きなら、打鍵のままの綴り (`pia` の後の `no`) と、続きを補った綴り (`Andr` の後の `oi` → oid)。続きでなければ None
/// 打ち終えた英単語に続くかなは、助詞のことが多いので補わない (`key` の後の `wo` を word にしない)。
fn Lattice::continuations(self : Lattice) -> Array[String]? {
  let { dictionary, symbols, .. } = self
  let head = trailing_letters(self.left)
  let typed = String::from_array(symbols)
  let is_whole = continued_ends(dictionary, head, symbols).contains(
    symbols.length(),
  )
  let word = [..head, ..symbols.map(c => c.to_ascii_lowercase())]
  let completed = if head is [] ||
    word.length() < COMPLETED_LETTERS ||
    (is_finished(dictionary, head) && @romaji.is_kana(symbols)) {
    None
  } else {
    dictionary
    .english()
    .bind(root => dictionary.advance_all(root, word.iter()))
    .map(prefix => {
      dictionary
      .completions(prefix, COMPLETIONS, max_cost=max_cost(symbols, 0))
      .iter()
      // 空白を省いた見出し (`claudecode`) は、表記と文字が対応しない
      .filter(surface => surface.to_lower().has_prefix(String::from_array(word)))
      .map(surface => {
        let rest = surface.to_array()[word.length():]
        "\{typed}\{String::from_array(rest)}"
      })
      .to_array()
    })
  }
  if is_whole {
    Some([typed, ..completed.unwrap_or([])])
  } else {
    completed
  }
}
