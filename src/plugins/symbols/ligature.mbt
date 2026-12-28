///|
/// 上から順に置き換えるので、ほかのキーを含むキーを先に書く。
let ligatures : Array[(String, String)] = [
  ("<-->", "⟷"),
  ("<==>", "⟺"),
  ("<--", "⟵"),
  ("-->", "⟶"),
  ("<==", "⟸"),
  ("==>", "⟹"),
  ("!==", "≢"),
  ("<->", "↔"),
  ("<=>", "⇔"),
  ("</-", "↚"),
  ("-/>", "↛"),
  ("<-", "←"),
  ("->", "→"),
  ("=>", "⇒"),
  ("===", "≡"),
  ("!=", "≠"),
  ("/=", "≠"),
  ("~=", "≈"),
  ("<<<", "⋘"),
  (">>>", "⋙"),
  ("<<", "≪"),
  (">>", "≫"),
  ("<>", "◇"),
  ("<=", "≤"),
  (">=", "≥"),
  ("+-", "±"),
  ("---", "—"),
  ("--", "–"),
  ("_|_", "⊥"),
  ("//", "∥"),
  ("||", "‖"),
  ("|>", "▷"),
  ("<|", "◁"),
  ("|-", "⊢"),
  ("|=", "⊨"),
  ("::", "∷"),
  (":=", "≔"),
  ("=:", "≕"),
  ("/\\", "∧"),
  ("\\/", "∨"),
  ("...", "…"),
  ("zh", "←"),
  ("zj", "↓"),
  ("zk", "↑"),
  ("zl", "→"),
  ("zx", "×"),
  ("z[", "『"),
  ("z]", "』"),
]

///|
/// 記号列を 1 つの記号にする。
pub(all) struct Ligature {}

///|
pub impl @plugins.Plugin for Ligature with fn preprocess(_, symbols) {
  let chars = symbols.to_array()
  let is_path = path_symbols(chars)
  let out = StringBuilder()
  let mut start = 0
  for i, c in chars {
    if is_path[i] {
      out.write_string(replace_ligatures(String::from_array(chars[start:i])))
      out.write_char(c)
      start = i + 1
    }
  }
  out.write_string(replace_ligatures(String::from_array(chars[start:])))
  out.to_string()
}

///|
fn replace_ligatures(symbols : String) -> String {
  // 英単語 (`puzzle`) の `zl` などを置き換えないように、`zz` で区切る
  symbols
  .split("zz")
  .map(part => {
    ligatures.fold(init=part.to_owned(), (part, entry) => {
      part.replace_all(old=entry.0, new=entry.1)
    })
  })
  .join("zz")
}
