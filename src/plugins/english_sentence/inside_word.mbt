///|
/// 英単語の途中 (`fix|s`) に打った ASCII の文字を、変換せずにアプリに渡す。かなの打鍵 (フリック入力) は変換する。
pub(all) struct InsideWord {}

///|
pub impl @plugins.Plugin for InsideWord with fn on_key(_, event, next~) {
  let is_letter = (c : Char?) => c is Some(c) && c.is_ascii_alphabetic()
  let is_inside = event.raw is None &&
    event.command is Insert(c) &&
    c.is_ascii() &&
    is_letter(event.left.iter().last()) &&
    is_letter(event.right.get_char(0))
  next(if is_inside { { ..event, command: Exit, } } else { event })
}
