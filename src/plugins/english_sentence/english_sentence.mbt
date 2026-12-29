///|
/// 空白を含む打鍵を空白で区切り、英単語でない区切りだけを変換する (`claude codewotukau` → claude code を使う)。すべて英単語なら、英語の文のまま残る。
/// 最初の空白は Shift+Space で入れる。Space は変換に使うので、`I` や `make` だけでは英語の文と判定できない。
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
/// 空白に続けて Space を押したら、日本語を打った後なら変換し、英単語の後なら次の空白を入れる。
pub impl @plugins.Plugin for EnglishSentence with fn on_key(self, event, next~) {
  let is_space = event.command is Convert &&
    event.raw is Some(raw) &&
    (
      event.press.modifiers.shift ||
      (
        !(event.selection is Some({ index: Some(_), .. })) &&
        raw.contains(" ") &&
        self.is_english_chunk(
          raw.split(" ").last().unwrap().to_owned(),
          unfinished=false,
        )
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
