///|
/// 記号を日本語の約物にする。数字に挟まれた `.` `,` `/` は、小数・桁区切り・日付などなので変えない。負の数の前の `,` (`1,-2`) と、行頭か空白の後の短い拡張子 (`.rs,`) の `.` も変えない。長音はローマ字の解釈に含まれるので、エンジンが扱う。
/// 英数字に挟まれた `.` (`foo.sendTo`) も変えないが、打鍵では `desu.korekara` と区別できないので、変換結果で判定する。
/// `=` は、名前の区切り (`レヴィ＝ストロース`) かどうかを、変換結果で判定する。
pub(all) struct Punctuation {}

///|
pub impl @plugins.Plugin for Punctuation with fn on_convert(_, request, next~) {
  let chars = request.symbols.map(s => s.first_char())
  let is_path = path_symbols(chars)
  let is_digit = i => chars.get(i) is Some('0'..<='9')
  let symbols = request.symbols.mapi((i, symbol) => {
    let text = match chars[i] {
      _ if is_path[i] => return symbol
      '.' | ',' | '/' if is_digit(i - 1) && is_digit(i + 1) => return symbol
      ',' if is_digit(i - 1) && chars.get(i + 1) == Some('-') && is_digit(i + 2) =>
        return symbol
      '.' if is_extension(request.left, chars, i) => return symbol
      '.' => "。"
      ',' => "、"
      '/' => "・"
      '[' => "「"
      ']' => "」"
      '~' => "〜"
      '!' => "！"
      '?' => "？"
      _ => return symbol
    }
    { ..symbol, text, }
  })
  let response = next({ ..request, symbols, })
  let response = if symbols.any(s => s.text == "=") {
    response.map_text(text => with_name_separators(request.left, text))
  } else {
    response
  }
  // かな配列で打った `。` は句点なので、変えない
  if symbols.any(s => s is { text: "。", typed: ".", }) &&
    !symbols.any(s => s.text == "。" && s.typed != ".") {
    response.map_text(text => with_word_dots(request.left, text))
  } else {
    response
  }
}

///|
/// 英数字に挟まれた `。` を `.` にする。
fn with_word_dots(left : String, text : String) -> String {
  replace_between(left, text, '。', '.', c => {
    c is ('a'..<='z' | 'A'..<='Z' | '0'..<='9')
  })
}

///|
/// カタカナに挟まれた `=` を `＝` にする。
fn with_name_separators(left : String, text : String) -> String {
  replace_between(left, text, '=', '＝', c => c is ('ァ'..<='ヺ' | 'ー'))
}

///|
/// `left` に続く `text` の中の、両隣の文字が `is_side` を満たす `old` を `new` にする。
fn replace_between(
  left : String,
  text : String,
  old : Char,
  new : Char,
  is_side : (Char) -> Bool,
) -> String {
  let chars = left.to_array()
  let start = chars.length()
  chars.append(text.to_array())
  let is_side = i => chars.get(i) is Some(c) && is_side(c)
  for i in start..<chars.length() {
    if chars[i] == old && is_side(i - 1) && is_side(i + 1) {
      chars[i] = new
    }
  }
  String::from_array(chars[start:])
}

///|
/// 句点とみなさない拡張子の、最大の長さ。文の続き (`.sore,`) と区別するために短くする
const EXTENSION_LETTERS : Int32 = 3

///|
/// `at` の `.` が、行頭か空白の後にあり、後ろの短い綴りが文字以外で終わるか
fn is_extension(left : String, chars : ArrayView[Char], at : Int32) -> Bool {
  let before = if at > 0 { chars.get(at - 1) } else { left.iter().last() }
  guard before is (None | Some(' ' | '\n')) else { return false }
  let mut end = at + 1
  while chars.get(end) is Some(c) && c.is_ascii_alphabetic() {
    end += 1
  }
  end > at + 1 &&
  end - at - 1 <= EXTENSION_LETTERS &&
  chars.get(end) is Some(',' | ' ' | ')' | '/')
}
