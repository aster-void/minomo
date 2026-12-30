///|
/// zenz に読みをそのまま渡し、生成した文字列を変換結果にするエンジン
struct PlainZenz {
  zenz : @zenz.Zenz
  /// 直近の変換に使った推論の結果。打鍵で変わるのは末尾の読みだけなので、それより前の読みの推論を省く。
  mut generated : Array[Generated]
}

///|
priv struct Generated {
  left : String
  kana : String
  text : String
}

///|
pub fn PlainZenz::load(model~ : String) -> PlainZenz raise {
  { zenz: @zenz.Zenz::load(model), generated: [], }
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
/// 変換する読みと、続きの打鍵でかなが決まる末尾の英字 (`k`・`sh`) に分ける。
fn split_pending(kana : ArrayView[Char]) -> (ArrayView[Char], String) {
  let mut end = kana.length()
  while end > 0 && kana[end - 1].is_ascii_lowercase() {
    end -= 1
  }
  (kana[:end], String::from_array(kana[end:]))
}

///|
priv enum Part {
  Reading(ArrayView[Char])
  Symbol(Char)
}

///|
/// 記号の前後で区切る。zenz は記号を別の文字に変えることがあるので (`≤` → `痔痔痔`)、記号を渡さない。
fn split_symbols(kana : ArrayView[Char]) -> Array[Part] {
  let parts = []
  let mut start = 0
  for i, c in kana {
    if @zenz.is_symbol(c) {
      if start < i {
        parts.push(Reading(kana[start:i]))
      }
      parts.push(Symbol(c))
      start = i + 1
    }
  }
  if start < kana.length() {
    parts.push(Reading(kana[start:]))
  }
  parts
}

///|
fn PlainZenz::generate(
  self : PlainZenz,
  left : String,
  kana : String,
) -> String raise @engine.EngineError {
  let text = self.zenz.generate(left, @romaji.to_katakana(kana)) catch {
    // 感動詞など (「うう」「わわ」) では同じ語を繰り返し続ける。ほとんどは、かなのままが正しい
    Runaway => return kana
    error => raise EngineError("zenz: \{error}")
  }
  if text == "" {
    raise EngineError("変換結果が空")
  }
  text
}

///|
/// 英単語を区別できないので、空白を含む打鍵は、すべて英語の文とみなして変換しない。
fn is_english_sentence(input : @engine.Input) -> Bool {
  input.symbols.contains(" ")
}

///|
/// 打鍵のかな。綴りからパスとわかるもののほかの `/` は、`・` にする。
fn to_kana(symbols : String) -> String {
  let chars = symbols.to_array()
  let { separators, ambiguous, } = @path.Separators::new(chars, is_english=_ => {
    false
  })
  @romaji.to_kana(@path.separate(chars, [..separators, ..ambiguous.flatten()]))
}

///|
/// 英単語を区別しないので、すべてかなにする。
pub impl @engine.Engine for PlainZenz with fn reading(_, input) {
  if is_english_sentence(input) {
    return input.symbols
  }
  to_kana(input.symbols)
}

///|
pub impl @engine.Engine for PlainZenz with fn live(self, input) {
  if is_english_sentence(input) {
    let ends = Array::makei(input.symbols.char_length(), i => i + 1)
    return { text: input.symbols, ends, others: [], suggestions: [], }
  }
  let kana = to_kana(input.symbols).to_array()
  let (reading, pending) = split_pending(kana)
  let generated = []
  let mut text = ""
  for part in split_symbols(reading) {
    match part {
      Symbol(c) => text = "\{text}\{c}"
      Reading(reading) =>
        for kana in split_reading(reading) {
          let left = "\{input.left}\{text}"
          let result = match
            self.generated
            .iter()
            .find_first(g => g.kana == kana && g.left == left) {
            Some(result) => result
            None => { left, kana, text: self.generate(left, kana), }
          }
          generated.push(result)
          text = "\{text}\{result.text}"
        }
    }
  }
  self.generated = generated
  let ends = []
  for unit in @romaji.read(input.symbols.to_array()) {
    ends.push(ends.last().unwrap_or(0) + unit.length)
  }
  { text: "\{text}\{pending}", ends, others: [], suggestions: [], }
}

///|
pub impl @engine.Engine for PlainZenz with fn convert(self, input) {
  let first = @engine.Engine::live(self, input).text
  if is_english_sentence(input) {
    return @engine.Candidates::plain(first, [])
  }
  let kana = to_kana(input.symbols)
  @engine.Candidates::plain(first, if kana == first { [] } else { [kana] })
}

///|
pub impl @engine.Engine for PlainZenz with fn accepted(_, _, _) {
  ()
}
