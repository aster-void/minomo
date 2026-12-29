///|
/// 辞書ごとに基準の違う Mozc-UT のコストは使わない。
/// 8000 では、よく使う語の変換が 9000 の 1.6 倍変わり、10000 では「メスガキ口調」などの正解が zenz に渡す候補に残らない。
const COST : Int32 = 9000

///|
/// dictionary/scripts/mozc-ut.sh の出力 (読み・表記)。すべての語が名詞。
pub fn words(
  text : String,
  parts : Map[String, @dictionary.PartOfSpeech],
) -> Array[@dictionary.Word] raise {
  guard parts.get("名詞,一般,*,*,*,*,*") is Some(noun) else {
    fail("無い品詞: 名詞,一般")
  }
  let words = []
  for line in text.split("\n") {
    if line == "" {
      continue
    }
    guard line.split("\t").to_array() is [reading, surface] else {
      fail("Mozc-UT の辞書: \{line}")
    }
    words.push(@dictionary.Word::{
      reading: reading.to_owned(),
      token: {
        left: noun,
        right: noun,
        cost: COST,
        surface: surface.to_owned(),
      },
    })
  }
  words
}
