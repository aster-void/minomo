///|
/// 記号を日本語の約物にする。数字に挟まれた `.` `,` `/` は、小数・桁区切り・日付などなので変えない。長音はローマ字の解釈に含まれるので、エンジンが扱う。
pub(all) struct Punctuation {}

///|
pub impl @plugins.Plugin for Punctuation with fn preprocess(_, symbols) {
  let chars = symbols.to_array()
  let is_path = path_symbols(chars)
  let is_digit = i => chars.get(i) is Some('0'..<='9')
  String::from_array(
    chars.mapi((i, c) => {
      match c {
        _ if is_path[i] => c
        '.' | ',' | '/' if is_digit(i - 1) && is_digit(i + 1) => c
        '.' => '。'
        ',' => '、'
        '/' => '・'
        '[' => '「'
        ']' => '」'
        '~' => '〜'
        '!' => '！'
        '?' => '？'
        _ => c
      }
    }),
  )
}
