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
fn is_word(c : Char) -> Bool {
  c.is_ascii_alphabetic() || c.is_ascii_digit()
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
  @english.is_japanese(chars[start]) &&
  !chars.get(end).map_or(false, is_word)
}

///|
/// 日本語と英数字の間にスペースを入れる。笑いの `w` の前後には入れない。
/// 打ちかけのローマ字の前に入れると、子音を打つたびに表示がずれるので、末尾の短い小文字の前には入れない。
pub(all) struct SpaceScripts {}

///|
pub impl @plugins.Plugin for SpaceScripts with fn on_convert(_, request, next~) {
  next(request).map_text(text => {
    insert_spaces(request.left, text, (chars, i) => {
      if @english.is_japanese(chars[i]) {
        is_word(chars[i - 1]) && !is_laughter(chars, i - 1)
      } else {
        @english.is_japanese(chars[i - 1]) &&
        is_word(chars[i]) &&
        !is_laughter(chars, i) &&
        !(chars.length() - i <= PENDING_LENGTH &&
        chars[i:].all(c => c.is_ascii_lowercase()))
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
      guard chars[i - 1].is_ascii_digit() && chars[i].is_ascii_alphabetic() else {
        return false
      }
      let mut start = i - 1
      while start > 0 &&
            (chars[start - 1].is_ascii_digit() || chars[start - 1] is '.') {
        start -= 1
      }
      let mut end = i
      while end < chars.length() && chars[end].is_ascii_alphabetic() {
        end += 1
      }
      !(start > 0 && chars[start - 1].is_ascii_alphabetic()) &&
      !(chars.get(end) is Some(c) && c.is_ascii_digit()) &&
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
          @english.is_japanese(before) ||
          (
            is_word(before) &&
            chars.get(i + 1) is Some(inside) &&
            @english.is_japanese(inside)
          )
        (')', after) => @english.is_japanese(after)
        _ => false
      }
    })
  })
}
