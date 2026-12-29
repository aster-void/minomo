///|
/// HTML の文字参照 (`&ne;`・`&#8800;`・`&#x2260;`) を、文字にする。
struct Html {
  table : Map[String, String]
}

///|
pub fn Html::new() -> Html {
  { table: parse_table(html_table), }
}

///|
pub impl @plugins.Plugin for Html with fn preprocess(self, symbols) {
  guard symbols.contains("&") else { return symbols }
  let out = StringBuilder()
  let mut rest = symbols[:]
  while rest.split_once("&") is Some((before, after)) {
    out.write_view(before)
    if after.split_once(";") is Some((name, next)) &&
      self.reference(name) is Some(text) {
      out.write_string(text)
      rest = next
    } else {
      out.write_char('&')
      rest = after
    }
  }
  out.write_view(rest)
  out.to_string()
}

///|
fn Html::reference(self : Html, name : StringView) -> String? {
  guard name.strip_prefix("#") is Some(digits) else {
    return self.table.get(name.to_owned())
  }
  let code = match digits {
    ['x' | 'X', .. hex] => parse_code(hex, 16)
    _ => parse_code(digits, 10)
  }
  match code {
    // エンジンは、英数字を打鍵として読む
    Some('a'..<='z' | 'A'..<='Z' | '0'..<='9') => None
    Some('\u{0}'..<='\u{1F}' | '\u{7F}'..<='\u{9F}') => None
    Some(c) => Some(c.to_string())
    None => None
  }
}
