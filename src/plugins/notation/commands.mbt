///|
/// `\` に続く LaTeX の記号のコマンド (`\neq`・`\mathbb{R}`) と絵文字の英語名 (`\saxophone`) を、記号にする。
/// 引数を取るコマンド (`\frac`) は変えない。
/// 打鍵には、綴りの終わりを示す空白が無いので、最長の綴りに一致させる (`\inwo` → ∈を)。
/// 分かち書きの無い日本語の打鍵では、`\` の後ろのローマ字が綴りに一致することがある (`\neko` → ≠子)。
/// 打鍵の末尾が綴りの途中なら、続きを予測する (`tanosii\sax` → 楽しい🎷)。
struct Commands {
  /// 初めて `\` を打ったときに作る
  table : Lazy[Table]
}

///|
priv struct Table {
  latex : Map[String, String]
  emoji : Map[String, String]
  /// 最長の綴りの文字数
  longest : Int32
  /// 予測に出す綴り。同じ段階で一致したときに、先に出す順
  names : Array[Name]
  /// 予測に出すキーワードと、その記号の代表の綴り。並びは `names` と同じ
  keywords : Array[(String, Name)]
}

///|
/// `\` に続く綴りと、その記号
priv struct Name {
  name : String
  text : String
}

///|
pub(all) struct Emoji {
  text : String
  /// 綴り。1 つ以上あり、中心的なものから並べる。先頭を代表とする
  names : Array[String]
  /// 置き換えには使わず、予測だけに使う語
  keywords : Array[String]
}

///|
/// 絵文字の綴りが LaTeX のコマンドと同じなら、LaTeX を優先する。
pub fn Commands::new(emoji~ : () -> Array[Emoji]) -> Commands {
  { table: Lazy(() => Table::new(parse_table(latex_table), emoji())), }
}

///|
fn Table::new(latex : Map[String, String], emojis : Array[Emoji]) -> Table {
  let names = []
  for name, text in latex {
    // そのままの綴りに置き換えるコマンドは、記号ではない
    if !text.iter().any(c => c is ('a'..<='z')) {
      names.push(((0, name.char_length()), Name::{ name, text, }))
    }
  }
  let emoji = Map([])
  let keywords = []
  for entry in emojis {
    let text = entry.text
    for name in entry.names {
      emoji[name] = text
    }
    // LaTeX のコマンドと同じ綴り (`smile`) は、置き換えに使えないので、キーワードとして扱う
    let owned = entry.names.filter(name => !latex.contains(name))
    for position, name in owned {
      names.push(((position, name.char_length()), { name, text, }))
    }
    let taken = entry.names.filter(name => latex.contains(name))
    for position, keyword in [..taken, ..entry.keywords] {
      let name = Name::{ name: owned.get(0).unwrap_or(entry.names[0]), text, }
      keywords.push(((position, keyword.char_length()), (keyword, name)))
    }
  }
  names.sort_by_key(entry => entry.0)
  keywords.sort_by_key(entry => entry.0)
  let longest = [latex, emoji].fold(init=0, (longest, table) => {
    table
    .keys()
    .fold(init=longest, (longest, name) => {
      @cmp.maximum(longest, name.char_length())
    })
  })
  {
    latex,
    emoji,
    longest,
    names: names.map(entry => entry.1),
    keywords: keywords.map(entry => entry.1),
  }
}

///|
pub impl @plugins.Plugin for Commands with fn on_convert(self, request, next~) {
  let { symbols, purpose, .. } = request
  guard symbols.any(s => s.text == "\\") else { return next(request) }
  let table = self.table.force()
  let chars = symbols.map(s => s.first_char())
  let out = []
  // 打鍵の末尾の、続きを予測する綴り。`\` の位置と、その前の記号の数
  let mut unfinished = None
  // Windows のパス (`C:\Users\camera`) では、LaTeX のコマンドだけを置き換える
  let mut in_path = false
  let mut at = 0
  while at < chars.length() {
    if chars[at] == '\\' {
      in_path = in_path || chars.get(at - 1) is Some(':')
      let rest = chars[at + 1:]
      if !in_path && !(rest is []) && rest.all(is_name) {
        unfinished = Some((at, out.length()))
      }
      if table.longest_match(rest, emoji=!in_path) is Some((length, text)) {
        let end = at + 1 + length
        out.push(@plugins.Symbol::merge(symbols[at:end], text))
        at = end
        continue
      }
    }
    out.push(symbols[at])
    at += 1
  }
  let replaced = { ..request, symbols: out, }
  guard purpose is (Live | Candidates) && unfinished is Some((start, head)) else {
    return next(replaced)
  }
  let name = String::from_array(chars[start + 1:])
  let (suggested, continues) = table.suggest(name)
  guard !(suggested is []) else { return next(replaced) }
  let before : @plugins.Response = if head == 0 {
    {
      symbols: [],
      candidates: @engine.Candidates::plain("", []),
      suggestions: [],
      ends: [],
    }
  } else {
    next({ ..request, symbols: out[:head].to_owned(), })
  }
  let candidates = suggested.map(entry => @engine.Candidate::{
    text: "\{before.candidates.first.text}\{entry.text}",
    description: Some("\\\{entry.name}"),
  })
  let is_exact = table.get(name, emoji=true) is Some(_)
  let typed = symbols[start:]
  // 短い綴りの後ろに、ほかの打鍵が続いている (`\pide` → πで)
  let is_followed = !is_exact &&
    !continues &&
    out.length() - head < typed.length()
  let shown = if is_followed {
    next(replaced)
  } else {
    append(before, if is_exact { out[head:] } else { typed })
  }
  if purpose is Live {
    return { ..shown, suggestions: candidates, }
  }
  let { first, rest, } = shown.candidates
  let ordered = if is_followed {
    [first, ..candidates, ..rest]
  } else {
    [..candidates, first, ..rest]
  }
  let seen = Set([])
  let unique = ordered.filter(c => seen.insert_and_check(c.text))
  { ..shown, candidates: { first: unique[0], rest: unique[1:].to_owned(), }, }
}

///|
/// 変換結果の後ろに、変換しない記号を加える。
fn append(
  response : @plugins.Response,
  tail : ArrayView[@plugins.Symbol],
) -> @plugins.Response {
  let ends = response.ends.copy()
  let mut at = response.symbols
    .iter()
    .fold(init=0, (at, symbol) => at + symbol.typed.char_length())
  for symbol in tail {
    at += symbol.typed.char_length()
    ends.push(at)
  }
  let text = tail.map(s => s.text).join("")
  {
    ..response.map_text(before => "\{before}\{text}"),
    symbols: [..response.symbols, ..tail],
    ends,
  }
}

///|
/// 予測する綴りに使う文字。数字と記号を含む綴り (`mathbb{R}`・`8ball`) は、その手前まで打てば予測に出る。
fn is_name(c : Char) -> Bool {
  c is ('a'..<='z' | 'A'..<='Z' | '-')
}

///|
fn Table::get(self : Table, name : String, emoji~ : Bool) -> String? {
  match self.latex.get(name) {
    None if emoji => self.emoji.get(name)
    text => text
  }
}

///|
/// `chars` の先頭にある最長の綴りの長さと、置き換え後の文字列
fn Table::longest_match(
  self : Table,
  chars : ArrayView[Char],
  emoji~ : Bool,
) -> (Int32, String)? {
  let longest = @cmp.minimum(self.longest, chars.length())
  for length = longest; length > 0; length = length - 1 {
    if self.get(String::from_array(chars[:length]), emoji~) is Some(text) {
      return Some((length, text))
    }
  }
  None
}

///|
const MAX_SUGGESTIONS : Int32 = 9

///|
/// `typed` から予測する綴りと記号と、`typed` で始まる、より長い綴りがあるか。
/// キーワードは多くの絵文字に共通するので (`face`)、`typed` で始まる綴りより後ろに置く。
fn Table::suggest(self : Table, typed : String) -> (Array[Name], Bool) {
  let exact = []
  let prefix = []
  let word = []
  let partial = []
  for entry in self.names {
    let name = entry.name
    if name == typed {
      exact.push(entry)
    } else if name.has_prefix(typed) {
      prefix.push(entry)
    } else if name.contains("-\{typed}") {
      word.push(entry)
    } else if typed.length() >= 3 && name.contains(typed) {
      partial.push(entry)
    }
  }
  let keyword_exact = []
  let keyword_prefix = []
  for entry in self.keywords {
    let (keyword, name) = entry
    if keyword == typed {
      keyword_exact.push(name)
    } else if keyword.has_prefix(typed) {
      keyword_prefix.push(name)
    }
  }
  let found = []
  let seen = Set([])
  for
    entry in [
      ..exact, ..prefix, ..keyword_exact, ..keyword_prefix, ..word, ..partial,
    ] {
    if found.length() == MAX_SUGGESTIONS {
      break
    }
    if seen.insert_and_check(entry.text) {
      found.push(entry)
    }
  }
  (found, !(prefix is []))
}
