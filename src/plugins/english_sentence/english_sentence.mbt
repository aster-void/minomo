///|
/// 空白を含む打鍵を英語の文とみなし、変換しない。
/// 最初の空白は Shift+Space で入れる。Space は変換に使うので、`I` や `make` だけでは英語の文と判定できない。
pub(all) struct EnglishSentence {}

///|
pub impl @plugins.Plugin for EnglishSentence with fn on_key(_, event, next~) {
  let is_space = event.command is Convert &&
    event.raw is Some(raw) &&
    (raw.contains(" ") || event.press.modifiers.shift)
  next(if is_space { { ..event, command: Insert(' '), } } else { event })
}

///|
pub impl @plugins.Plugin for EnglishSentence with fn is_literal(_, symbols) {
  symbols.contains(" ")
}
