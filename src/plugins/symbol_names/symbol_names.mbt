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
pub impl @plugins.Plugin for SymbolNames with fn candidates(
  self,
  raw~,
  symbols~,
) {
  let table = self.table.force()
  // 記号だけの打鍵 (`-`) は、`-` を除くと空文字列になる
  let name = raw.to_lower().replace_all(old="-", new="")
  let found = []
  for key in Set::from_array([raw, name, @romaji.to_kana(symbols.to_array())]) {
    found.append(table.get_or_default(key, []))
  }
  found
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
