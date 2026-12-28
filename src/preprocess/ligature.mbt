///|
/// 上から順に置き換えるので、ほかのキーを含むキーを先に書く。
let ligatures : Array[(String, String)] = [
  ("<->", "↔"),
  ("<-", "←"),
  ("->", "→"),
  ("=>", "⇒"),
  ("!=", "≠"),
  ("<=", "≦"),
  (">=", "≧"),
  ("+-", "±"),
  ("--", "–"),
  ("...", "…"),
  ("zh", "←"),
  ("zj", "↓"),
  ("zk", "↑"),
  ("zl", "→"),
]

///|
fn ligature(symbols : String) -> String {
  ligatures.fold(init=symbols, (symbols, entry) => {
    symbols.replace_all(old=entry.0, new=entry.1)
  })
}
