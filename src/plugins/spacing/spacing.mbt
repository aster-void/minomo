///|
/// `text` の文字の前のうち、`needs` が true を返す位置にスペースを入れる。`needs` には、左文脈を含む文字列と位置を渡す。
fn insert_spaces(
  left : String,
  text : String,
  needs : (Array[Char], Int32) -> Bool,
) -> String {
  let chars = left.to_array()
  let start = chars.length()
  chars.append(text.to_array())
  let out = StringBuilder()
  for i in start..<chars.length() {
    if i > 0 && needs(chars, i) {
      out.write_char(' ')
    }
    out.write_char(chars[i])
  }
  out.to_string()
}

///|
/// 約物は含まない。
fn is_japanese(c : Char) -> Bool {
  c
  is ('ぁ'..<='ゖ'
  | 'ァ'..<='ヺ'
  | 'ー'
  | '々'
  | '\u{3400}'..<='\u{4DBF}'
  | '\u{4E00}'..<='\u{9FFF}')
}

///|
fn is_letter(c : Char) -> Bool {
  c is ('a'..<='z' | 'A'..<='Z')
}

///|
fn is_digit(c : Char) -> Bool {
  c is ('0'..<='9')
}

///|
/// ローマ字の打ちかけとみなす、末尾の小文字の最大の長さ (`sh`・`ky`)。
const PENDING_LENGTH : Int32 = 2

///|
/// `at` の文字が、日本語に続く笑いの `w` の並び (`草ww`) の 1 つか
fn is_laughter(chars : Array[Char], at : Int32) -> Bool {
  let mut start = at
  while start >= 0 && chars[start] is 'w' {
    start -= 1
  }
  let mut end = at
  while chars.get(end) is Some('w') {
    end += 1
  }
  end > at &&
  start >= 0 &&
  is_japanese(chars[start]) &&
  !(chars.get(end) is Some(c) && (is_letter(c) || is_digit(c)))
}

///|
/// 日本語と英数字の間にスペースを入れる。笑いの `w` の前後には入れない。
/// 打ちかけのローマ字の前に入れると、子音を打つたびに表示がずれるので、末尾の短い小文字の前には入れない。
pub(all) struct SpaceScripts {}

///|
pub impl @plugins.Plugin for SpaceScripts with fn on_convert(_, request, next~) {
  next(request).map_text(text => {
    insert_spaces(request.left, text, (chars, i) => {
      let is_word = c => is_letter(c) || is_digit(c)
      if is_japanese(chars[i]) {
        is_word(chars[i - 1]) && !is_laughter(chars, i - 1)
      } else {
        is_japanese(chars[i - 1]) &&
        is_word(chars[i]) &&
        !is_laughter(chars, i) &&
        !(chars.length() - i <= PENDING_LENGTH &&
        chars[i:].all(c => c is ('a'..<='z')))
      }
    })
  })
}

///|
/// `3D`・`4K`・`5G` のように単位でない読み方が多いものは含まない。
let units : Set[String] = Set([
  "nm", "mm", "cm", "m", "km", "mg", "g", "kg", "ml", "mL", "L", "ns", "ms", "s",
  "min", "h", "Hz", "kHz", "MHz", "GHz", "bit", "B", "kB", "KB", "MB", "GB", "TB",
  "KiB", "MiB", "GiB", "TiB", "bps", "kbps", "Mbps", "Gbps", "px", "pt", "dpi", "fps",
  "V", "W", "kW", "Wh", "mAh", "dB", "kcal",
])

///|
/// 数字と単位の間にスペースを入れる。英字に続く数字は、型番など (`iPhone5s`・`1h30m`) なので対象にしない。
pub(all) struct SpaceUnits {}

///|
pub impl @plugins.Plugin for SpaceUnits with fn on_convert(_, request, next~) {
  next(request).map_text(text => {
    insert_spaces(request.left, text, (chars, i) => {
      guard is_digit(chars[i - 1]) && is_letter(chars[i]) else { return false }
      let mut start = i - 1
      while start > 0 && (is_digit(chars[start - 1]) || chars[start - 1] is '.') {
        start -= 1
      }
      let mut end = i
      while end < chars.length() && is_letter(chars[end]) {
        end += 1
      }
      !(start > 0 && is_letter(chars[start - 1])) &&
      !(chars.get(end) is Some(c) && is_digit(c)) &&
      units.contains(String::from_array(chars[i:end]))
    })
  })
}

///|
/// 半角の括弧の外側にスペースを入れる。関数の呼び出し (`foo(bar)`) は、括弧の内側も外側も英数字なので対象にしない。
pub(all) struct SpaceParentheses {}

///|
pub impl @plugins.Plugin for SpaceParentheses with fn on_convert(
  _,
  request,
  next~,
) {
  next(request).map_text(text => {
    insert_spaces(request.left, text, (chars, i) => {
      match (chars[i - 1], chars[i]) {
        (before, '(') =>
          is_japanese(before) ||
          (
            (is_letter(before) || is_digit(before)) &&
            chars.get(i + 1) is Some(inside) &&
            is_japanese(inside)
          )
        (')', after) => is_japanese(after)
        _ => false
      }
    })
  })
}
