///|
/// 記号を日本語の約物にする。数字に挟まれた `.` `,` `/` は、小数・桁区切り・日付などなので変えない。長音はローマ字の解釈に含まれるので、エンジンが扱う。
/// 英数字に挟まれた `.` (`foo.sendTo`) も変えないが、打鍵では `desu.korekara` と区別できないので、変換結果で判定する。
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
  let chars = left.to_array()
  let start = chars.length()
  chars.append(text.to_array())
  let is_word = i => chars.get(i) is Some('a'..<='z' | 'A'..<='Z' | '0'..<='9')
  for i in start..<chars.length() {
    if chars[i] is '。' && is_word(i - 1) && is_word(i + 1) {
      chars[i] = '.'
    }
  }
  String::from_array(chars[start:])
}
