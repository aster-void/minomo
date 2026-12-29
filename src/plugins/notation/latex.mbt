///|
/// LaTeX の記号のコマンド (`\neq`・`\mathbb{R}`) を、記号にする。引数を取るコマンド (`\frac`) は変えない。
/// 打鍵には、コマンドの終わりを示す空白が無いので、`latex.tsv` にある最長の綴りをコマンドとみなす (`\inwo` → ∈を)。
/// 分かち書きの無い日本語の打鍵では、`\` の後ろのローマ字がコマンドに一致することがある (`\niiku` → ∋行く)。
struct Latex {
  table : Map[String, String]
  /// 最長の綴りの文字数
  longest : Int32
}

///|
pub fn Latex::new() -> Latex {
  let table = parse_table(latex_table)
  let longest = table
    .keys()
    .fold(init=0, (longest, name) => @cmp.maximum(longest, name.char_length()))
  { table, longest, }
}

///|
pub impl @plugins.Plugin for Latex with fn preprocess(self, symbols) {
  guard symbols.contains("\\") else { return symbols }
  let chars = symbols.to_array()
  let out = StringBuilder()
  let mut at = 0
  while at < chars.length() {
    if chars[at] == '\\' && self.command(chars[at + 1:]) is Some((length, text)) {
      out.write_string(text)
      at += 1 + length
    } else {
      out.write_char(chars[at])
      at += 1
    }
  }
  out.to_string()
}

///|
/// `chars` の先頭のコマンドの長さと、置き換え後の文字列
fn Latex::command(self : Latex, chars : ArrayView[Char]) -> (Int32, String)? {
  let longest = @cmp.minimum(self.longest, chars.length())
  for length = longest; length > 0; length = length - 1 {
    if self.table.get(String::from_array(chars[:length])) is Some(text) {
      return Some((length, text))
    }
  }
  None
}
