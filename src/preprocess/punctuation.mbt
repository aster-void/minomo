///|
/// 日本語の約物にする。数字に挟まれた `.` `,` `-` `/` は、小数・桁区切り・日付などなので変えない。
fn punctuation(symbols : String) -> String {
  let chars = symbols.to_array()
  let is_digit = i => chars.get(i) is Some('0'..<='9')
  String::from_array(
    chars.mapi((i, c) => {
      match c {
        '.' | ',' | '-' | '/' if is_digit(i - 1) && is_digit(i + 1) => c
        '.' => '。'
        ',' => '、'
        '-' => 'ー'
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
