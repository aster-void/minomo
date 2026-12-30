///|
/// 合字と日本語の約物にした記号を、打鍵のままにした変換を、変換キーで選ぶ候補の 2 番目に加える (`a->b` → a->b)。
/// `。` と `、` は変えない。日本語の文で、`.` と `,` のままにすることはほとんど無い。
pub(all) struct RawSymbols {}

///|
pub impl @plugins.Plugin for RawSymbols with fn on_convert(_, request, next~) {
  let response = next(request)
  let { first, rest, } = response.candidates
  guard request.purpose is Candidates &&
    with_typed_symbols(
      first.text,
      response.symbols,
      is_replaced=typed => !(typed is ("." | "," | "...")),
      is_target=(_, _, _) => true,
    )
    is Some(text) &&
    text != first.text else {
    return response
  }
  let candidate = @engine.Candidate::plain(text)
  let rest = [candidate, ..rest.iter().filter(c => c.text != text)]
  { ..response, candidates: { first, rest, }, }
}

///|
/// `text` の記号のうち、打鍵が `is_replaced` を、`text` の中の範囲が `is_target` を満たすものを、`symbols` の打鍵に戻す。
/// 記号は、`text` と `symbols` に同じ順に並ぶ。`text` に見つからない記号があれば、対応がわからないので None
fn with_typed_symbols(
  text : String,
  symbols : Array[@plugins.Symbol],
  is_replaced~ : (String) -> Bool,
  is_target~ : (ArrayView[Char], Int32, Int32) -> Bool,
) -> String? {
  let chars = text.to_array()
  let out = StringBuilder()
  let mut at = 0
  for symbol in symbols {
    // 綴り (`\alpha`・`zh`) から作った記号は戻さない
    let is_slash = symbol.text == "/"
    if (symbol.text == symbol.typed && !is_slash) ||
      symbol.typed.has_prefix("\\") ||
      !symbol.typed.iter().all(c => c.is_ascii_punctuation()) ||
      !is_replaced(symbol.typed) {
      continue
    }
    // 内側のプラグインが、すでに打鍵に戻していることもある
    let shown = [symbol.text, symbol.typed]
    // エンジンが日本語の区切りとみなした `/`
    if is_slash {
      shown.push("・")
    }
    let shown = shown.map(s => s.to_array())
    let found = at => shown.iter().find_first(s => chars[at:].has_prefix(s))
    let start = at
    while at < chars.length() && found(at) is None {
      at += 1
    }
    guard found(at) is Some(old) else { return None }
    let end = at + old.length()
    out.write_string(String::from_array(chars[start:at]))
    if is_target(chars, at, end) {
      out.write_string(symbol.typed)
    } else {
      out.write_string(String::from_array(chars[at:end]))
    }
    at = end
  }
  out.write_string(String::from_array(chars[at:]))
  Some(out.to_string())
}
