///|
/// ASCII の英字の打鍵を、ローマ字でなく英字とみなし、打鍵のままの候補を先頭にする。英字の区間 (`split`) を含まない打鍵は変えない。
/// 記法 (`\alpha`) を記号にするプラグインより内側、約物・合字のプラグインより外側に置く。
struct LiteralLetters {
  /// 直前の変換での、かなの区間の変換結果。続きを打つ間、前の区間を変換し直さない
  mut converted : Array[(@plugins.Request, @plugins.Response)]
}

///|
pub fn LiteralLetters::new() -> LiteralLetters {
  { converted: [], }
}

///|
/// 記号列の区間
priv enum Part {
  /// 英字を含む、ASCII の文字の並び
  Letters(ArrayView[@plugins.Symbol])
  Kana(ArrayView[@plugins.Symbol])
}

///|
/// 英字の区間は、最初の英字から、ASCII の文字が続く所まで。打鍵の先頭か空白から英字まで続く記号と数字も含む (`.env`)。かなに続く記号と数字は含まない。
fn split(symbols : ArrayView[@plugins.Symbol]) -> Array[Part] {
  let parts = []
  let chars = symbols.map(s => s.first_char())
  let mut done = 0
  let mut at = 0
  while at < chars.length() {
    if !chars[at].is_ascii_alphabetic() {
      at += 1
      continue
    }
    let head = chars[done:at]
      .rev_iter()
      .take_while(c => c.is_ascii() && c != ' ')
      .count()
    let start = if at == head || chars[at - head - 1] == ' ' {
      at - head
    } else {
      at
    }
    if start > done {
      parts.push(Kana(symbols[done:start]))
    }
    done = at + chars[at:].iter().take_while(c => c.is_ascii()).count()
    parts.push(Letters(symbols[start:done]))
    at = done
  }
  if done < symbols.length() {
    parts.push(Kana(symbols[done:]))
  }
  parts
}

///|
/// 打鍵のままの変換結果
fn as_typed(symbols : ArrayView[@plugins.Symbol]) -> @plugins.Response {
  let ends = []
  let mut at = 0
  for symbol in symbols {
    at += symbol.typed.char_length()
    ends.push(at)
  }
  let text = symbols.map(s => s.text).join("")
  {
    symbols: symbols.to_owned(),
    candidates: @engine.Candidates::plain(text, []),
    suggestions: [],
    ends,
  }
}

///|
/// 候補は、英字の区間を打鍵のままにした変換、英字もローマ字とみなした変換の 1 位、かなの区間 1 つだけを替えた変換、残りの順に並べる。
pub impl @plugins.Plugin for LiteralLetters with fn on_convert(
  self,
  request,
  next~,
) {
  let parts = split(request.symbols)
  guard parts.any(part => part is Letters(_)) else { return next(request) }
  let converted = []
  let responses = []
  let mut text = ""
  let ends = []
  let mut typed = 0
  for part in parts {
    let response = match part {
      Letters(symbols) => as_typed(symbols)
      Kana(symbols) => {
        let part = {
          ..request,
          left: "\{request.left}\{text}",
          symbols: symbols.to_owned(),
        }
        let response = match
          self.converted.iter().find_first(c => c.0 == part) {
          Some((_, response)) => response
          None => next(part)
        }
        converted.push((part, response))
        response
      }
    }
    responses.push(response)
    text += response.candidates.first.text
    ends.append(response.ends.map(end => typed + end))
    typed += response.symbols
      .iter()
      .fold(init=0, (length, s) => length + s.typed.char_length())
  }
  self.converted = converted
  let whole = next(request)
  let first = @engine.Candidate::plain(text)
  if request.purpose is Reading {
    return { ..whole, candidates: { first, rest: [], }, }
  }
  let rest = [whole.candidates.first]
  let texts = responses.map(r => r.candidates.first.text)
  for i, response in responses {
    let before = texts[:i].join("")
    let after = texts[i + 1:].join("")
    for candidate in response.candidates.rest {
      rest.push({ ..candidate, text: "\{before}\{candidate.text}\{after}", })
    }
  }
  rest.append(whole.candidates.rest)
  let seen = Set::from_array([text])
  let rest = rest.filter(c => seen.insert_and_check(c.text))
  {
    ..whole,
    candidates: { first, rest, },
    ends: if request.purpose is Live {
      ends
    } else {
      []
    },
  }
}

///|
/// 打鍵の末尾の、ASCII の文字の並び。英字が無いか、最後の語に記法 (`\alpha`) があれば None
fn trailing_letters(typed : String) -> String? {
  let chars = typed.to_array()
  let length = chars.rev_iter().take_while(c => c.is_ascii()).count()
  let run = String::from_array(chars[chars.length() - length:])
  if run.iter().any(c => c.is_ascii_alphabetic()) &&
    !run
    .trim_end(chars=" ")
    .rev_iter()
    .take_while(c => c != ' ')
    .any(c => c == '\\') {
    Some(run)
  } else {
    None
  }
}

///|
/// 入力中の英字の区間の後の Space で、空白を入れる。
pub let insert_space : @plugins.KeyRule = KeyRule(event => {
  if event.command is Convert &&
    event.live is Some(_) &&
    event.raw is Some(raw) &&
    trailing_letters(raw) is Some(_) {
    Some(Insert(' '))
  } else {
    None
  }
})

///|
/// 打鍵の全体が英字の区間なら、打鍵のままの候補を先頭に戻す。打鍵の全体をローマ字の読みとみなして候補の先頭に加えるプラグイン (`enka` → エンカ) より外側に置く。
/// 内側のプラグインが記号と空白を直した後に同じ文字列になった候補も、1 つにまとめる。
pub(all) struct TypedFirst {}

///|
pub impl @plugins.Plugin for TypedFirst with fn on_convert(_, request, next~) {
  let response = next(request)
  let typed = request.typed()
  let { first, rest, } = response.candidates
  let first = if trailing_letters(typed) == Some(typed) {
    rest.iter().find_first(c => c.text == typed).unwrap_or(first)
  } else {
    first
  }
  let seen = Set::from_array([first.text])
  let rest = [response.candidates.first, ..rest].filter(c => {
    seen.insert_and_check(c.text)
  })
  { ..response, candidates: { first, rest, }, }
}
