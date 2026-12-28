///|
/// パスか URL の一部なので、日本語の記号に置き換えない文字か。
/// `/` と `.` `~` `:` が隣り合えば (`./..`・`~/`・`https://`)、そこから次の `,` までをパスとみなす。
/// パスの中でも、後ろに英数字が続かない `.` は句点にする。
fn path_symbols(chars : Array[Char]) -> Array[Bool] {
  let is_path = Array::make(chars.length(), false)
  let mut in_path = false
  let mut at = 0
  while at < chars.length() {
    let mut end = at
    while end < chars.length() && chars[end] is ('.' | '/' | '~' | ':') {
      end += 1
    }
    let run = chars[at:end]
    if run is [] {
      in_path = in_path && chars[at] != ','
      at += 1
      continue
    }
    let starts = run.contains('/') && run.any(c => c != '/')
    in_path = in_path || starts
    let followed = chars.get(end) is Some('a'..<='z' | 'A'..<='Z' | '0'..<='9')
    for i in at..<end {
      is_path[i] = starts || (in_path && (chars[i] is '/' || followed))
    }
    at = end
  }
  is_path
}
