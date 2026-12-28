///|
fn dictionary(words : Array[String]) -> @dictionary.Dictionary raise {
  @dictionary.Dictionary::parse(
    @dictionary.build({
      words: [words.join("\n")],
      connections: "7\n\{"0\n".repeat(49)}",
      parts: (
        #|0 BOS/EOS,*,*,*,*,*,*
        #|1 名詞,一般,*,*,*,*,*
        #|2 名詞,固有名詞,一般,*,*,*,*
        #|3 名詞,サ変接続,*,*,*,*,*
        #|4 名詞,数,アラビア数字,*,*,*,*
        #|5 記号,アルファベット,*,*,*,*,*
        #|6 記号,一般,*,*,*,*,*
      ),
      english: "Zenn",
      excluded: "",
    }),
  )
}

///|
test "search" {
  let dictionary = dictionary([
    "ぜん\t1\t1\t5000\t善", "の\t1\t1\t10\tの", "こんにちは\t1\t1\t100\tこんにちは",
    "れんあい\t1\t1\t100\t恋愛", "れんない\t1\t1\t200\t連ない", "ど\t1\t1\t10\t度",
  ])
  let texts = (symbols : String) => {
    search(dictionary, symbols.to_array(), 2).map(p => p.text)
  }
  // 英単語と日本語の語を、同じコストで比べる
  assert_eq(texts("zennno"), ["Zennの", "善の"])
  assert_eq(texts("ZENNno")[0], "Zennの")
  assert_eq(texts("konnichiha")[0], "こんにちは")
  assert_eq(texts("rennai"), ["恋愛", "連ない"])
  // 辞書に無い文字も失わない
  assert_eq(texts("5do→k")[0], "5度→k")
  assert_eq(texts("ぬ")[0], "ぬ")
  assert_eq(texts("漢")[0], "漢")
}
