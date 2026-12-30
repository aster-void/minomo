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
pub impl @plugins.Plugin for Ligature with fn on_convert(_, request, next~) {
  let { symbols, .. } = request
  let is_path = @path.literals(
    symbols.map(s => s.first_char()),
    left=request.left,
  )
  let is_z = i => symbols.get(i) is Some({ text: "z", .. }) && !is_path[i]
  // 子音に続く `z` は、英単語の一部 (`Franzl`)。`n` は 1 つなら英単語、2 つなら ん とみなす
  let is_consonant = i => {
    symbols.get(i) is Some(symbol) &&
    symbol.first_char()
    is ('b'..<='d' | 'f'..<='h' | 'j'..<='n' | 'p'..<='t' | 'v'..<='y')
  }
  let in_word = i => {
    is_z(i) &&
    is_consonant(i - 1) &&
    !(symbols[i - 1].text == "n" &&
    symbols.get(i - 2) is Some({ text: "n", .. }))
  }
  let out = []
  let mut start = 0
  let mut at = 0
  while at < symbols.length() {
    // 英単語 (`puzzle`) の `zl` などを置き換えないように、`zz` で区切る
    let length = if is_path[at] || in_word(at) {
      1
    } else if is_z(at) && is_z(at + 1) {
      2
    } else {
      at += 1
      continue
    }
    out.append(replace_ligatures(symbols[start:at]))
    out.append(symbols[at:at + length].to_owned())
    at += length
    start = at
  }
  out.append(replace_ligatures(symbols[start:]))
  next({ ..request, symbols: out, })
}

///|
fn replace_ligatures(
  symbols : ArrayView[@plugins.Symbol],
) -> Array[@plugins.Symbol] {
  ligatures.fold(init=symbols.to_owned(), (symbols, entry) => {
    let (old, new) = entry
    let old = old.to_array().map(c => c.to_string())
    let matches = at => {
      at + old.length() <= symbols.length() &&
      old.mapi((i, c) => symbols[at + i].text == c).all(matched => matched)
    }
    let out = []
    let mut at = 0
    while at < symbols.length() {
      if matches(at) {
        out.push(@plugins.Symbol::merge(symbols[at:at + old.length()], new))
        at += old.length()
      } else {
        out.push(symbols[at])
        at += 1
      }
    }
    out
  })
}
