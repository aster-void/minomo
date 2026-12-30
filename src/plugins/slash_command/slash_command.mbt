///|
/// スラッシュコマンド (`/commit`) の入力中の ASCII の文字を、変換せずにアプリに渡す。
/// 渡すのは、行頭か空白の後の `/` と、`/` で始まる空白区切りの語の続き (英数字と `-_:/.`)。かなの打鍵 (フリック入力) は変換する。
pub(all) struct SlashCommand {}

///|
fn is_command_char(c : Char) -> Bool {
  c.is_ascii_alphabetic() ||
  c is ('0'..<='9') ||
  c is ('-' | '_' | ':' | '/' | '.')
}

///|
pub impl @plugins.Plugin for SlashCommand with fn on_key(_, event, next~) {
  let is_command = event.raw is None &&
    event.command is Insert(c) &&
    c.is_ascii() &&
    (
      (
        c == '/' &&
        event.left.rev_iter().next() is (None | Some(' ' | '\t' | '\n'))
      ) ||
      (is_command_char(c) && in_command(event.left))
    )
  next(if is_command { { ..event, command: Exit, } } else { event })
}

///|
/// 左文脈の末尾の空白区切りの語が、`/` で始まり、以降が `is_command_char` だけか
fn in_command(left : String) -> Bool {
  let word = left.rev_iter().take_while(c => !(c is (' ' | '\t' | '\n')))
  let chars = word.collect()
  chars.length() > 0 &&
  chars.last() is Some('/') &&
  chars.iter().all(is_command_char)
}
