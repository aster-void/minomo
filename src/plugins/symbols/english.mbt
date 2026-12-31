///|
/// 空白を含むか、英語の文に続く打鍵の変換結果のうち、日本語を含まない区間の記号 (`I use it.`・`a -> b`) と、英単語に続く区切りの記号 (`これは React, `) を、打鍵のままにする。
pub(all) struct EnglishSymbols {}

///|
pub impl @plugins.Plugin for EnglishSymbols with fn on_convert(
  _,
  request,
  next~,
) {
  let response = next(request)
  if @english.may_be_sentence(request.left, request.typed()) {
    response.map_text(text => {
      with_typed_symbols(
        text,
        response.symbols,
        is_replaced=_ => true,
        is_target=is_in_english,
      ).unwrap_or(text)
    })
  } else {
    response
  }
}

///|
/// `start` から `end` までの記号を、打鍵のままにするか。空白で区切った区間に日本語が無い記号と、英単語に続く区切りの記号が当たる。
fn is_in_english(chars : ArrayView[Char], start : Int32, end : Int32) -> Bool {
  let is_english = c => !@english.is_japanese(c)
  let is_mark = c => {
    c is (',' | '.' | '!' | '?' | '、' | '。' | '！' | '？' | '…')
  }
  let is_word = (c : Char) => c.is_ascii_alphabetic() || c.is_ascii_digit()
  let starts_in_english = chars[:start]
    .rev_iter()
    .take_while(c => c != ' ')
    .all(is_english)
  if starts_in_english &&
    chars[end:].iter().take_while(c => c != ' ').all(is_english) {
    return true
  }
  guard chars[start:end].all(is_mark) &&
    chars[:start].rev_iter().drop_while(is_mark).next() is Some(before) &&
    is_word(before) &&
    chars[end:].iter().drop_while(is_mark).next() is Some(after) else {
    return false
  }
  // 区間の後ろの日本語まで見ると、`Vue,Sveltewotukau` を打つ間、表示が `,` と `、` を行き来する
  after == ' ' || (starts_in_english && is_word(after))
}
