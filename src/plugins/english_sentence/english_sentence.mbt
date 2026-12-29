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
pub impl @plugins.Plugin for EnglishSentence with fn on_convert(
  _,
  request,
  next~,
) {
  let typed = request.typed()
  guard typed.contains(" ") else { return next(request) }
  {
    symbols: request.symbols,
    candidates: @engine.Candidates::plain(typed, []),
    ends: Array::makei(typed.char_length(), i => i + 1),
  }
}
