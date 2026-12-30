///|
/// 空白を含むか、英語の文に続く打鍵の変換結果のうち、日本語を含まない区間の記号を、打鍵のままにする (`I use it.`・`a -> b`)。
pub(all) struct EnglishSymbols {}

///|
pub impl @plugins.Plugin for EnglishSymbols with fn on_convert(
  _,
  request,
  next~,
) {
  let response = next(request)
  if request.symbols.any(s => s.typed == " ") ||
    @english.is_in_sentence(request.left) {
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
/// `start` から `end` までを含む、空白で区切った区間に、日本語が無いか
fn is_in_english(chars : ArrayView[Char], start : Int32, end : Int32) -> Bool {
  let is_english = (c : Char) => {
    !(c
    is ('ぁ'..<='ゖ'
    | 'ァ'..<='ヺ'
    | 'ー'
    | '々'
    | '\u{3400}'..<='\u{4DBF}'
    | '\u{4E00}'..<='\u{9FFF}'))
  }
  chars[:start].rev_iter().take_while(c => c != ' ').all(is_english) &&
  chars[end:].iter().take_while(c => c != ' ').all(is_english)
}
