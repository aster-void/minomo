///|
/// 英単語の後の Space で空白を入れる。空白を含む打鍵の変換は、エンジンが行う。
struct EnglishSentence {
  /// `@engine.Engine::is_english`
  is_english : (String) -> Bool
}

///|
pub fn EnglishSentence::new(is_english~ : (String) -> Bool) -> EnglishSentence {
  { is_english, }
}

///|
/// 左文脈 `left` に続く打鍵 `raw` のライブ変換の結果 `live` が、英単語で終わっているか。
/// 変換結果で判定するので、`make` (負け) や `i` (い) のように日本語と重なる綴りは、日本語として表示している間は英単語とみなさない。
fn EnglishSentence::ends_with_english(
  self : EnglishSentence,
  left : String,
  raw : String,
  live : String,
) -> Bool {
  let chunk = raw.split(" ").last().unwrap().to_owned()
  // ライブ変換は、末尾を打ちかけのローマ字とみなす (`um` → うm) が、Space を押したので打ち終えている
  if !@romaji.is_kana(chunk.to_array()) &&
    (self.is_english)(chunk) &&
    chunk.iter().any(c => c.is_ascii_alphabetic()) {
    return true
  }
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
  // 数字と記号だけの打鍵は、英語の文の中でだけ英語とみなす
  let has_letter = word.iter().any(c => c.is_ascii_alphabetic())
  word != "" &&
  !is_unfinished_kana &&
  (
    has_letter ||
    (is_whole && (raw.contains(" ") || @english.is_in_sentence(left)))
  ) &&
  (is_capitalized || (self.is_english)(word))
}

///|
/// 行頭か。左文脈が空か改行で終わる。行頭の空白のインデントは許す。
fn is_line_start(left : String) -> Bool {
  match left.rev_iter().drop_while(c => c == ' ' || c == '\t').next() {
    None | Some('\n') => true
    _ => false
  }
}

///|
/// Markdown の行頭の記号 (`-`・`*`・`+`・`>`・`#`〜`######`・`1.`)
fn is_list_marker(raw : String) -> Bool {
  let chars = raw.to_array()
  match chars {
    ['-' | '*' | '+' | '>'] => true
    ['#', ..] => chars.length() <= 6 && chars.iter().all(c => c == '#')
    [.. digits, '.'] =>
      digits.length() > 0 && digits.iter().all(c => c is ('0'..<='9'))
    _ => false
  }
}

///|
/// Shift+Space と、英単語の後の Space で空白を入れる。空白に続く Space は、`core` がその空白を除いて変換する。
/// Markdown の行頭の記号の後の Space も空白にする (`- あ`)。
pub impl @plugins.Plugin for EnglishSentence with fn on_key(self, event, next~) {
  let is_space = event.command is Convert &&
    event.raw is Some(raw) &&
    (
      event.press.modifiers.shift ||
      (is_list_marker(raw) && is_line_start(event.left)) ||
      (
        event.live is Some(live) &&
        !raw.has_suffix(" ") &&
        self.ends_with_english(event.left, raw, live())
      )
    )
  next(if is_space { { ..event, command: Insert(' '), } } else { event })
}
