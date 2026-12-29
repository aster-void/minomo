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
pub impl @plugins.Plugin for Html with fn on_convert(self, request, next~) {
  let { symbols, .. } = request
  let out = []
  let mut at = 0
  while at < symbols.length() {
    if symbols[at].text == "&" &&
      symbols[at:].search_by(s => s.text == ";") is Some(length) {
      let end = at + length + 1
      let name = symbols[at + 1:end - 1].map(s => s.text).join("")
      if self.reference(name) is Some(text) {
        out.push(@plugins.Symbol::merge(symbols[at:end], text))
        at = end
        continue
      }
    }
    out.push(symbols[at])
    at += 1
  }
  next({ ..request, symbols: out, })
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
