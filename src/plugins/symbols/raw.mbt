///|
/// 合字と日本語の約物にした記号を、打鍵のままにした変換を、変換キーで選ぶ候補の 2 番目に加える (`a->b` → a->b)。
/// `。` と `、` は変えない。日本語の文で、`.` と `,` のままにすることはほとんど無い。
pub(all) struct RawSymbols {}

///|
pub impl @plugins.Plugin for RawSymbols with fn on_convert(_, request, next~) {
  let response = next(request)
  let { first, rest, } = response.candidates
  guard request.purpose is Candidates &&
    with_raw_symbols(first.text, response.symbols) is Some(text) &&
    text != first.text else {
    return response
  }
  let candidate = @engine.Candidate::plain(text)
  let rest = [candidate, ..rest.iter().filter(c => c.text != text)]
  { ..response, candidates: { first, rest, }, }
}

///|
/// `text` の記号を、`symbols` の打鍵に戻す。`text` に見つからない記号があれば、対応がわからないので None
fn with_raw_symbols(text : String, symbols : Array[@plugins.Symbol]) -> String? {
  let out = StringBuilder()
  let mut rest = text[:]
  for symbol in symbols {
    let { text, typed, } = symbol
    if text == typed ||
      typed is ("." | "," | "...") ||
      !typed.iter().all(c => c.is_ascii_punctuation()) ||
      typed.has_prefix("\\") {
      continue
    }
    guard rest.split_once(text) is Some((before, after)) else { return None }
    out.write_view(before)
    out.write_string(typed)
    rest = after
  }
  out.write_view(rest)
  Some(out.to_string())
}
