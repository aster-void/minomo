///|
/// ファイルのコストはすべて 8000 で、よく使う語かどうかを表さない。
/// 8000 では、よく使う語の変換が 9000 の 1.6 倍変わり、10000 では「メスガキ口調」などの正解が zenz に渡す候補に残らない。
const COST : Int32 = 9000

///|
/// Mozc-UT の辞書 (読み・左品詞・右品詞・コスト・表記)。品詞の番号は Mozc の id.def と対応せず、すべての語が名詞。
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
    guard line.split("\t").to_array()
      is [reading, "0000", "0000", "8000", surface] else {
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
