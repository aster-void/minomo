///|
/// zenz に読みをそのまま渡し、生成した文字列を変換結果にするエンジン
struct Generative {
  zenz : @zenz.Zenz
}

///|
pub fn Generative::load(model~ : String) -> Generative raise {
  { zenz: @zenz.Zenz::load(model), }
}

///|
/// 1 回の推論に渡す読みの文字数。zenz は長い読み (実測では 144 文字) で変換結果の一部を欠落させる。
const READING_LENGTH : Int32 = 80

///|
/// `READING_LENGTH` 以下に分割する。できるだけ句読点の直後で区切る。
fn split_reading(kana : ArrayView[Char]) -> Array[String] {
  let mut rest = kana
  let parts = []
  while rest.length() > READING_LENGTH {
    let mut end = READING_LENGTH
    for i in 0..<READING_LENGTH {
      if rest[i] is ('、' | '。' | '！' | '？') {
        end = i + 1
      }
    }
    parts.push(String::from_array(rest[:end]))
    rest = rest[end:]
  }
  parts.push(String::from_array(rest))
  parts
}

///|
fn to_katakana(hiragana : String) -> String {
  String::from_iter(
    hiragana
    .iter()
    .map(c => {
      if c is ('ぁ'..<='ゖ') {
        (c.to_int() + 0x60).unsafe_to_char()
      } else {
        c
      }
    }),
  )
}

///|
/// 変換する読みと、続きの打鍵でかなが決まる末尾の英字 (`k`・`sh`) に分ける。
fn split_pending(kana : ArrayView[Char]) -> (ArrayView[Char], String) {
  let mut end = kana.length()
  while end > 0 && kana[end - 1].is_ascii_lowercase() {
    end -= 1
  }
  (kana[:end], String::from_array(kana[end:]))
}

///|
pub impl @engine.Engine for Generative with fn live(self, input) {
  let kana = @romaji.to_kana(input.symbols.to_array()).to_array()
  let (reading, pending) = split_pending(kana)
  let mut text = ""
  for part in split_reading(reading) {
    if part == "" {
      continue
    }
    let converted = self.zenz.generate(
      "\{input.left}\{text}",
      to_katakana(part),
    ) catch {
      // 感動詞など (「うう」「わわ」) では同じ語を繰り返し続ける。ほとんどは、かなのままが正しい
      Runaway => part
      error => raise EngineError("zenz: \{error}")
    }
    if converted == "" {
      raise EngineError("変換結果が空")
    }
    text = "\{text}\{converted}"
  }
  "\{text}\{pending}"
}

///|
pub impl @engine.Engine for Generative with fn convert(self, input) {
  let first = @engine.Engine::live(self, input)
  let kana = @romaji.to_kana(input.symbols.to_array())
  { first, rest: if kana == first { [] } else { [kana] }, }
}

///|
pub impl @engine.Engine for Generative with fn accepted(_, _, _) {
  ()
}
