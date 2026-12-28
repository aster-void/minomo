///|
#external
priv type Handle

///|
#borrow(path)
extern "C" fn zenz_load(path : Bytes) -> Handle = "mushin_zenz_load"

///|
extern "C" fn zenz_is_null(handle : Handle) -> Bool = "mushin_zenz_is_null"

///|
#borrow(prompt, out)
extern "C" fn zenz_generate(
  handle : Handle,
  prompt : Bytes,
  prompt_len : Int32,
  out : FixedArray[Byte],
  out_cap : Int32,
) -> Int32 = "mushin_zenz_generate"

///|
/// zenz をプロセス内で動かすエンジン。モデルはプロセスの終了まで保持する。
struct Zenz {
  handle : Handle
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
pub fn Zenz::load(path : String) -> Zenz raise @engine.EngineError {
  let handle = zenz_load(@utf8.encode("\{path}\u{0}"))
  if zenz_is_null(handle) {
    raise EngineError("モデルを読み込めない: \{path}")
  }
  let zenz = { handle, generated: [], }
  // 初回の推論だけ数百 ms かかるので、最初の打鍵の前に済ませる
  ignore(zenz.generate("", "あ"))
  zenz
}

///|
/// モデルに渡す左文脈の文字数。
const LEFT_LENGTH : Int32 = 40

///|
/// zenz v3 のプロンプト: U+EE02 左文脈 U+EE00 読み (カタカナ) U+EE01 → 変換結果
/// 左文脈の記号は、変換結果に繰り返されることがあるので除く。
fn prompt(left : String, kana : String) -> String {
  let left = left.split("\n").last().unwrap_or("").to_owned()
  let chars = left.to_array().filter(c => !is_symbol(c))
  let left = if chars == [] {
    // 文脈なしは学習データに少なく、精度が落ちる。文頭であることを「。」で示す
    "。"
  } else if chars.length() > LEFT_LENGTH {
    String::from_array(chars[chars.length() - LEFT_LENGTH:])
  } else {
    String::from_array(chars)
  }
  "\u{EE02}\{left}\u{EE00}\{to_katakana(kana)}\u{EE01}"
}

///|
/// 1 回の推論に渡す読みの文字数。zenz は長い読み (実測では 144 文字) で変換結果の一部を欠落させる。
const READING_LENGTH : Int32 = 80

///|
/// `READING_LENGTH` 以下に分割する。できるだけ句読点の直後で区切る。
fn split_reading(kana : String) -> Array[String] {
  let mut rest = kana.to_array()
  let parts = []
  while rest.length() > READING_LENGTH {
    let mut end = READING_LENGTH
    for i in 0..<READING_LENGTH {
      if rest[i] is ('、' | '。' | '！' | '？') {
        end = i + 1
      }
    }
    parts.push(String::from_array(rest[:end]))
    rest = rest[end:].to_owned()
  }
  parts.push(String::from_array(rest))
  parts
}

///|
priv enum Part {
  Reading(String)
  Symbol(Char)
}

///|
/// 変換の対象にならない記号 (矢印・数学記号・ダッシュなど)。日本語の約物と ASCII は含まない。
fn is_symbol(c : Char) -> Bool {
  c is ('\u{2010}'..<='\u{2BFF}' | '±' | '×')
}

///|
/// 記号の前後で区切る。zenz は記号を別の文字に変えることがあるので (`≤` → `痔痔痔`)、記号を渡さない。
fn split_symbols(kana : String) -> Array[Part] {
  let parts = []
  let reading = StringBuilder()
  let flush = () => {
    if !reading.is_empty() {
      parts.push(Reading(reading.to_string()))
      reading.reset()
    }
  }
  for c in kana {
    if is_symbol(c) {
      flush()
      parts.push(Symbol(c))
    } else {
      reading.write_char(c)
    }
  }
  flush()
  parts
}

///|
fn Zenz::convert_reading(
  self : Zenz,
  left : String,
  kana : String,
) -> String raise @engine.EngineError {
  let generated = []
  let mut text = ""
  for part in split_symbols(kana) {
    match part {
      Symbol(c) => text = "\{text}\{c}"
      Reading(reading) =>
        for reading in split_reading(reading) {
          let left = "\{left}\{text}"
          let result = match
            self.generated
            .iter()
            .find_first(g => g.kana == reading && g.left == left) {
            Some(result) => result
            None => { left, kana: reading, text: self.generate(left, reading), }
          }
          generated.push(result)
          text = "\{text}\{result.text}"
        }
    }
  }
  self.generated = generated
  text
}

///|
fn Zenz::generate(
  self : Zenz,
  left : String,
  kana : String,
) -> String raise @engine.EngineError {
  if kana == "" {
    return ""
  }
  let prompt = @utf8.encode(prompt(left, kana))
  let out = FixedArray::make(4096, b'\x00')
  let n = zenz_generate(self.handle, prompt, prompt.length(), out, out.length())
  match n {
    -1 => raise EngineError("読みをトークンに分割できない")
    -2 => raise EngineError("入力が長すぎる")
    -3 => raise EngineError("推論に失敗した")
    // 感動詞など (「うう」「わわ」) では同じ語を繰り返し続ける。ほとんどは、かなのままが正しい
    -4 => return kana
    _ => ()
  }
  let text = @utf8.decode(Bytes::from_array(out[:n])) catch {
    _ => raise EngineError("変換結果が UTF-8 でない")
  }
  if text == "" {
    raise EngineError("変換結果が空")
  }
  text
}

///|
pub impl @engine.Engine for Zenz with fn live(self, input) {
  let { kana, pending, } = read(input.symbols)
  "\{self.convert_reading(input.left, kana)}\{pending}"
}

///|
pub impl @engine.Engine for Zenz with fn convert(self, input) {
  let { kana, pending, } = read(input.symbols)
  let first = @engine.Engine::live(self, input)
  let reading = "\{kana}\{pending}"
  { first, rest: if reading == first { [] } else { [reading] }, }
}

///|
pub impl @engine.Engine for Zenz with fn accepted(_, _, _) {
  ()
}
