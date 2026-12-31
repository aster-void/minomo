///|
let parts : Map[String, @dictionary.PartOfSpeech] = {
  "a": PartOfSpeech(1),
  "b": PartOfSpeech(2),
}

///|
test "品詞とコストを、続く語に付ける" {
  let words = @dialect.words(
    "# 注釈\n@a\tb\t10\nけん おう/会う\n\n@b\tb\t20\nばい\n", parts,
  )
  let rows = words.map(word => {
    let { left, right, cost, surface, } = word.token
    "\{word.reading} \{surface} \{left.0} \{right.0} \{cost}"
  })
  assert_eq(rows, [
    "けん けん 1 2 10", "おう 会う 1 2 10", "ばい ばい 2 2 20",
  ])
}

///|
test "知らない品詞と、品詞の無い語を拒否する" {
  for text in ["@c\tb\t10\nけん", "けん"] {
    let rejected = try @dialect.words(text, parts) catch {
      _ => true
    } noraise {
      _ => false
    }
    assert_true(rejected)
  }
}

///|
test "漢字で始まる語すべてに、かなの表記を加える" {
  let word = (reading, surface) => @dictionary.Word::{
    reading,
    token: {
      left: PartOfSpeech(1),
      right: PartOfSpeech(2),
      cost: 3000,
      surface,
    },
  }
  let words = [
    word("がんばる", "頑張る"),
    word("がんばり", "頑張り"),
    word("がんばん", "岩盤"),
  ]
  let kana = @dialect.in_kana("# 注釈\nがんば/頑張\n", words)
  assert_eq(kana.map(word => (word.token.surface, word.token.cost)), [
    ("がんばる", -500),
    ("がんばり", -500),
  ])
  let rejected = try @dialect.in_kana("がんば/顔晴", words) catch {
    _ => true
  } noraise {
    _ => false
  }
  assert_true(rejected)
}
