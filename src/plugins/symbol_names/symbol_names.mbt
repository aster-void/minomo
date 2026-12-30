///|
/// 入力全体が記号の読み (`mugendai`) か英語名 (`em-dash`) なら、その記号を候補に加える。
struct SymbolNames {
  /// 読みごとの候補。初めて変換するときに作る
  table : Lazy[Map[String, Array[@engine.Candidate]]]
}

///|
pub fn SymbolNames::new() -> SymbolNames {
  { table: Lazy(() => parse(symbols)), }
}

///|
/// 候補の後ろに加える。同じ文字列の候補があれば、加える代わりに、その候補の説明にする。
pub impl @plugins.Plugin for SymbolNames with fn on_convert(
  self,
  request,
  next~,
) {
  let response = next(request)
  guard request.purpose is (Live | Candidates) else { return response }
  let table = self.table.force()
  let raw = request.typed()
  // 記号だけの打鍵 (`-`) は、`-` を除くと空文字列になる
  let name = raw.to_lower().replace_all(old="-", new="")
  let kana = @romaji.to_kana(
    response.symbols.map(s => s.text).join("").to_array(),
  )
  let candidates = [response.candidates.first, ..response.candidates.rest]
  for key in Set::from_array([raw, name, kana]) {
    for added in table.get_or_default(key, []) {
      match candidates.search_by(known => known.text == added.text) {
        None => candidates.push(added)
        Some(i) =>
          if candidates[i].description is None {
            candidates[i] = added
          }
      }
    }
  }
  {
    ..response,
    candidates: { first: candidates[0], rest: candidates[1:].to_owned(), },
  }
}

///|
/// 書式は symbols.tsv の先頭にある。
fn parse(text : String) -> Map[String, Array[@engine.Candidate]] {
  let table : Map[String, Array[@engine.Candidate]] = Map([])
  for line in text.split("\n") {
    if line == "" || line.has_prefix("#") {
      continue
    }
    guard line.split("\t").to_array() is [symbol, description, readings] else {
      abort("symbols.tsv: \{line}")
    }
    let text = match symbol.strip_prefix("U+") {
      Some(code) =>
        try @string.parse_int(code, radix=16) catch {
          _ => abort("symbols.tsv: \{line}")
        } noraise {
          code => code.unsafe_to_char().to_string()
        }
      None => symbol.to_owned()
    }
    let candidate = @engine.Candidate::{
      text,
      description: Some(description.to_owned()),
    }
    for reading in readings.split(" ") {
      table.get_or_init(reading.to_owned(), () => []).push(candidate)
    }
  }
  table
}
