///|
#external
priv type Handle

///|
#borrow(path)
extern "C" fn zenz_load(path : Bytes) -> Handle = "mushin_zenz_load"

///|
extern "C" fn zenz_is_null(handle : Handle) -> Bool = "mushin_zenz_is_null"

///|
#borrow(prompt, texts, scores)
extern "C" fn zenz_score(
  handle : Handle,
  prompt : Bytes,
  texts : Bytes,
  count : Int32,
  scores : FixedArray[Double],
) -> Int32 = "mushin_zenz_score"

///|
/// プロセス内で動かす zenz。モデルはプロセスの終了まで保持する。
struct Zenz {
  handle : Handle
}

///|
#derive(Debug)
pub suberror ZenzError {
  LoadFailed(path~ : String)
  Untokenizable
  TooLong
  InferenceFailed
}

///|
pub impl Show for ZenzError with fn output(self, logger) {
  logger.write_string(
    match self {
      LoadFailed(path~) => "モデルを読み込めない: \{path}"
      Untokenizable => "トークンに分割できない"
      TooLong => "入力が長すぎる"
      InferenceFailed => "推論に失敗した"
    },
  )
}

///|
pub fn Zenz::load(path : String) -> Zenz raise ZenzError {
  let handle = zenz_load(@utf8.encode("\{path}\u{0}"))
  if zenz_is_null(handle) {
    raise LoadFailed(path~)
  }
  let zenz = { handle, }
  // 初回の推論だけ数百 ms かかるので、最初の打鍵の前に済ませる
  ignore(zenz.score("", ["亜", "阿"]))
  zenz
}

///|
/// モデルに渡す左文脈の文字数。
const LEFT_LENGTH : Int32 = 40

///|
/// zenz v3 のプロンプトの左文脈 (U+EE02) まで。
///
/// 読み (U+EE00〜U+EE01) は渡さない。渡さないほうが、候補から選ぶときの正解が多く、速い。
fn prompt(left : String) -> String {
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
  "\u{EE02}\{left}"
}

///|
/// `left` に続く文としての、`texts` それぞれの対数確率。すべてに共通する書き出しの分は含まないので、互いの比較にだけ使える。
/// `texts` は llama.c の `MAX_TEXTS` 個まで。
pub fn Zenz::score(
  self : Zenz,
  left : String,
  texts : Array[String],
) -> FixedArray[Double] raise ZenzError {
  let scores = FixedArray::make(texts.length(), 0.0)
  let nul = "\u{0}"
  let joined = texts.map(text => "\{text}\{nul}").join("")
  match
    zenz_score(
      self.handle,
      @utf8.encode("\{prompt(left)}\{nul}"),
      @utf8.encode(joined),
      texts.length(),
      scores,
    ) {
    -1 => raise Untokenizable
    -2 => raise TooLong
    -3 => raise InferenceFailed
    _ => scores
  }
}
