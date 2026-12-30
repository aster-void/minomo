///|
/// パスか URL の一部なので、日本語の記号に置き換えない文字か。
/// `/` と `.` `~` `:` が隣り合えば (`./..`・`~/`・`https://`)、そこから次の `,` か空白までをパスとみなす。
/// パスの中でも、後ろに英数字が続かない `.` `?` などは、文の記号とみなす。
fn path_symbols(chars : Array[Char]) -> Array[Bool] {
  let is_path = Array::make(chars.length(), false)
  let is_word = i => chars.get(i) is Some('a'..<='z' | 'A'..<='Z' | '0'..<='9')
  let mut in_path = false
  let mut at = 0
  while at < chars.length() {
    let mut end = at
    while end < chars.length() && chars[end] is ('.' | '/' | '~' | ':') {
      end += 1
    }
    let run = chars[at:end]
    if run is [] {
      in_path = in_path && !(chars[at] is (',' | ' '))
      if in_path {
        while chars.get(end)
              is Some('?' | '=' | '&' | '#' | '%' | '+' | '-' | '_' | '@') {
          end += 1
        }
        if end == at {
          // `zhao` を `←ao` にしない
          is_path[at] = is_word(at)
          end += 1
        } else {
          for i in at..<end {
            is_path[i] = is_word(end)
          }
        }
        at = end
      } else {
        at += 1
      }
      continue
    }
    let starts = run.contains('/') && run.any(c => c != '/')
    in_path = in_path || starts
    let followed = is_word(end)
    for i in at..<end {
      is_path[i] = starts || (in_path && (chars[i] is '/' || followed))
    }
    at = end
  }
  is_path
}
