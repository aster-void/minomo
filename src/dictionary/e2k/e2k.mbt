///|
/// e2k の katakana_dict.jsonl (`{"word": "page", "kata": ["ページ"]}`) から、英単語と、対応するカタカナの語すべてを取り出す。
pub fn loanwords(text : String) -> Array[(String, Array[String])] raise {
  let words = []
  for line in text.split("\n") {
    if line == "" {
      continue
    }
    guard @json.parse(line) is { "word": String(word), "kata": Array(kata), .. } else {
      fail("e2k の辞書: \{line}")
    }
    let katakana = kata.map(k => {
      guard k is String(k) else { fail("e2k の辞書: \{line}") }
      k
    })
    words.push((word, katakana))
  }
  words
}
