///|
/// 空白を含む打鍵を空白で区切り、英単語でない区切りだけを変換する (`claude codewotukau` → claude code を使う)。すべて英単語なら、英語の文のまま残る。
struct EnglishSentence {
  /// `@engine.Engine::is_english` の `word` と `unfinished`
  is_english : (String, Bool) -> Bool
  /// 前回の変換。打鍵のたびに変わるのは最後の区切りだけなので、ほかの区切りを変換し直さない
  mut converted : Array[(@plugins.Request, @plugins.Response)]
}

///|
pub fn EnglishSentence::new(
  is_english~ : (String, Bool) -> Bool,
) -> EnglishSentence {
  { is_english, converted: [], }
}

///|
/// 空白を含まない打鍵が、英単語・数字・記号だけか。`unfinished` なら、末尾は打ちかけの英単語でもよい。
fn EnglishSentence::is_english_chunk(
  self : EnglishSentence,
  chunk : String,
  unfinished~ : Bool,
) -> Bool {
  // `\` に続く綴りは、記号になる
  guard chunk.iter().all(c => c.is_ascii() && c != '\\') else { return false }
  let words = [""]
  for c in chunk {
    if c.is_ascii_alphabetic() {
      words[words.length() - 1] += c.to_string()
    } else if c != '\'' {
      // `don't` は 1 語とみなす
      words.push("")
    }
  }
  let last = words.length() - 1
  words
  .mapi((i, word) => {
    word == "" || (self.is_english)(word, unfinished && i == last)
  })
  .all(english => english)
}

///|
/// 打鍵 `raw` のライブ変換の結果 `live` が、英単語で終わっているか。
/// 変換結果で判定するので、`make` (負け) や `i` (い) のように日本語と重なる綴りは、日本語として表示している間は英単語とみなさない。
fn EnglishSentence::ends_with_english(
  self : EnglishSentence,
  raw : String,
  live : String,
) -> Bool {
  let chunk = raw.split(" ").last().unwrap()
  let shown = live.to_array()
  let length = shown
    .rev_iter()
    .take_while(c => c.is_ascii() && c != ' ')
    .count()
  let word = String::from_array(shown[shown.length() - length:])
  let is_whole = word.length() == chunk.length()
  // 日本語に続く短い綴りは、打ちかけのローマ字かもしれない (`kyouk` → 虚 UK)
  let is_unfinished_kana = !is_whole &&
    word.length() <= 2 &&
    chunk.iter().last() is Some('a'..<='z' as c) &&
    !(c is ('a' | 'i' | 'u' | 'e' | 'o'))
  // 一覧に無くても、大文字で始めた綴りは、日本語の打鍵ではない (`I`・`Fireship`)
  let is_capitalized = chunk.has_suffix(word) &&
    word.get_char(0) is Some('A'..<='Z')
  // 数字と記号だけの打鍵は、空白で区切った英語の文の中でだけ英語とみなす
  let has_letter = word.iter().any(c => c.is_ascii_alphabetic())
  word != "" &&
  !is_unfinished_kana &&
  (has_letter || (is_whole && raw.contains(" "))) &&
  (is_capitalized || self.is_english_chunk(word, unfinished=false))
}

///|
/// Shift+Space と、英単語の後の Space で空白を入れる。空白に続く Space は、`core` がその空白を除いて変換する。
pub impl @plugins.Plugin for EnglishSentence with fn on_key(self, event, next~) {
  let is_space = event.command is Convert &&
    event.raw is Some(raw) &&
    (
      event.press.modifiers.shift ||
      (
        event.live is Some(live) &&
        !raw.has_suffix(" ") &&
        self.ends_with_english(raw, live())
      )
    )
  next(if is_space { { ..event, command: Insert(' '), } } else { event })
}

///|
pub impl @plugins.Plugin for EnglishSentence with fn on_convert(
  self,
  request,
  next~,
) {
  guard request.symbols.any(s => s.typed == " ") else { return next(request) }
  let chunks = [[]]
  for symbol in request.symbols {
    if symbol.typed == " " {
      chunks.push([])
    } else {
      chunks[chunks.length() - 1].push(symbol)
    }
  }
  let converted = []
  let responses : Array[@plugins.Response] = []
  let mut text = ""
  for i, chunk in chunks {
    let symbols = if i == 0 {
      chunk
    } else {
      text += " "
      let space : @plugins.Symbol = { text: " ", typed: " ", }
      responses.push(as_typed([space]))
      chunk
    }
    let chunk = { ..request, left: request.left + text, symbols, }
    let is_last = i == chunks.length() - 1
    let response = if self.is_english_chunk(
        chunk.typed(),
        unfinished=is_last && request.purpose is Live,
      ) {
      as_typed(symbols)
    } else {
      let response = match self.converted.iter().find_first(c => c.0 == chunk) {
        Some((_, response)) => response
        None => next(chunk)
      }
      converted.push((chunk, response))
      response
    }
    // 予測は、打鍵の末尾の続きだけ
    let response = if request.purpose is Live && !is_last {
      { ..response, candidates: { ..response.candidates, rest: [], }, }
    } else {
      response
    }
    responses.push(response)
    text += response.candidates.first.text
  }
  self.converted = converted
  join(responses)
}

///|
fn as_typed(symbols : Array[@plugins.Symbol]) -> @plugins.Response {
  let text = symbols.map(s => s.typed).join("")
  {
    symbols,
    candidates: @engine.Candidates::plain(text, []),
    ends: Array::makei(text.char_length(), i => i + 1),
  }
}

///|
/// 区切りごとの変換結果をつなぐ。1 番目以外の候補は、1 つの区切りだけを替えたもので、最後の区切りを替えたものから並べる。
fn join(responses : Array[@plugins.Response]) -> @plugins.Response {
  let texts = responses.map(r => r.candidates.first.text)
  let rest = []
  for i = responses.length() - 1; i >= 0; i = i - 1 {
    let before = texts[:i].join("")
    let after = texts[i + 1:].join("")
    for candidate in responses[i].candidates.rest {
      rest.push({ ..candidate, text: before + candidate.text + after, })
    }
  }
  let ends = []
  let mut typed = 0
  for response in responses {
    ends.append(response.ends.map(end => typed + end))
    for symbol in response.symbols {
      typed += symbol.typed.char_length()
    }
  }
  {
    symbols: responses.iter().flat_map(r => r.symbols.iter()).to_array(),
    candidates: { first: @engine.Candidate::plain(texts.join("")), rest, },
    ends,
  }
}
