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
}

///|
pub fn Zenz::load(path : String) -> Zenz raise @engine.EngineError {
  let handle = zenz_load(@utf8.encode("\{path}\u{0}"))
  if zenz_is_null(handle) {
    raise EngineError("モデルを読み込めない: \{path}")
  }
  let zenz = { handle, }
  // 初回の推論だけ数百 ms かかるので、最初の打鍵の前に済ませる
  ignore(zenz.generate("", "あ"))
  zenz
}

///|
/// モデルに渡す左文脈の文字数。
const LEFT_LENGTH : Int32 = 40

///|
/// zenz v3 のプロンプト: U+EE02 左文脈 U+EE00 読み (カタカナ) U+EE01 → 変換結果
fn prompt(left : String, kana : String) -> String {
  let left = left.split("\n").last().unwrap_or("").to_owned()
  let chars = left.to_array()
  let left = if chars == [] {
    // 文脈なしは学習データに少なく、精度が落ちる。文頭であることを「。」で示す
    "。"
  } else if chars.length() > LEFT_LENGTH {
    String::from_array(chars[chars.length() - LEFT_LENGTH:])
  } else {
    left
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
fn Zenz::convert_reading(
  self : Zenz,
  left : String,
  kana : String,
) -> String raise @engine.EngineError {
  let mut text = ""
  for part in split_reading(kana) {
    text = "\{text}\{self.generate("\{left}\{text}", part)}"
  }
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
  let { kana, pending, } = read(input.raw)
  "\{self.convert_reading(input.left, kana)}\{pending}"
}

///|
pub impl @engine.Engine for Zenz with fn convert(self, input) {
  let { kana, pending, } = read(input.raw)
  let first = @engine.Engine::live(self, input)
  let rest = []
  for text in ["\{kana}\{pending}", input.raw] {
    if text != first && !rest.contains(text) {
      rest.push(text)
    }
  }
  { first, rest, }
}

///|
pub impl @engine.Engine for Zenz with fn accepted(_, _, _) {
  ()
}
