///|
/// 初めて変換するときに作る
let references : Lazy[Map[String, String]] = Lazy(() => parse_table(html_table))

///|
/// HTML の文字参照 (`&ne;`・`&#8800;`・`&#x2260;`) を、文字にする。
pub let html : @plugins.SymbolRule = SymbolRule((_, symbols) => {
  let out = []
  let mut at = 0
  while at < symbols.length() {
    if symbols[at].text == "&" &&
      symbols[at:].search_by(s => s.text == ";") is Some(length) {
      let end = at + length + 1
      let name = symbols[at + 1:end - 1].map(s => s.text).join("")
      if reference(name) is Some(text) {
        out.push(@plugins.Symbol::merge(symbols[at:end], text))
        at = end
        continue
      }
    }
    out.push(symbols[at])
    at += 1
  }
  out
})

///|
fn reference(name : StringView) -> String? {
  guard name.strip_prefix("#") is Some(digits) else {
    return references.force().get(name.to_owned())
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
