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
#borrow(prompt, out)
extern "C" fn zenz_generate(
  handle : Handle,
  prompt : Bytes,
  out : FixedArray[Byte],
  out_cap : Int32,
) -> Int32 = "mushin_zenz_generate"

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
  /// 同じ語を繰り返し続ける異常な生成
  Runaway
}

///|
pub impl Show for ZenzError with fn output(self, logger) {
  logger.write_string(
    match self {
      LoadFailed(path~) => "モデルを読み込めない: \{path}"
      Untokenizable => "トークンに分割できない"
      TooLong => "入力が長すぎる"
      InferenceFailed => "推論に失敗した"
      Runaway => "生成が終わらない"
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
/// 変換の対象にならない記号 (矢印・数学記号・ダッシュなど)。日本語の約物と ASCII は含まない。
pub fn is_symbol(c : Char) -> Bool {
  c is ('\u{2010}'..<='\u{2BFF}' | '±' | '×')
}

///|
/// zenz v3 のプロンプトの左文脈 (U+EE02) まで。記号は、変換結果に繰り返されることがあるので除く。
fn prompt(left : String) -> String {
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
  "\u{EE02}\{left}"
}

///|
/// `left` に続く文としての、`texts` それぞれの対数確率。すべてに共通する書き出しの分は含まないので、互いの比較にだけ使える。
/// `texts` は llama.c の `MAX_TEXTS` 個まで。
///
/// 読みは渡さない。渡さないほうが、候補から選ぶときの正解が多く、速い。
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
    0 => scores
    code => raise ZenzError::from_code(code)
  }
}

///|
/// `left` に続く、読み `katakana` の変換結果
pub fn Zenz::generate(
  self : Zenz,
  left : String,
  katakana : String,
) -> String raise ZenzError {
  // 左文脈・読み (U+EE00)・変換結果 (U+EE01) の順に並べる
  let prompt = "\{prompt(left)}\u{EE00}\{katakana}\u{EE01}\u{0}"
  let out = FixedArray::make(4096, b'\x00')
  let length = zenz_generate(
    self.handle,
    @utf8.encode(prompt),
    out,
    out.length(),
  )
  if length < 0 {
    raise ZenzError::from_code(length)
  }
  @utf8.decode(Bytes::from_array(out[:length])) catch {
    _ => raise InferenceFailed
  }
}

///|
/// llama.c の `ERR_*`
fn ZenzError::from_code(code : Int32) -> ZenzError {
  match code {
    -1 => Untokenizable
    -2 => TooLong
    -3 => InferenceFailed
    -4 => Runaway
    _ => abort("zenz の未知のエラー: \{code}")
  }
}
