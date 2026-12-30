///|
/// 入力全体が記号の読み (`mugendai`) か英語名 (`em-dash`) なら、その記号を候補に加える。
struct SymbolNames {
  /// 読みごとの候補。初めて変換するときに作る
  table : Lazy[Map[String, Array[Entry]]]
}

///|
/// `position` は、候補の中の位置 (0 が第 1 候補)。None なら後ろに加える
priv struct Entry {
  candidate : @engine.Candidate
  position : Int32?
}

///|
pub fn SymbolNames::new() -> SymbolNames {
  { table: Lazy(() => parse(symbols)), }
}

///|
/// 候補の後ろに加える。同じ文字列の候補があれば、加える代わりに、その候補の説明にする。
/// 位置を指定した記号は、後ろに加えた後で、その位置に挿入する (第 1 候補は動かさない。同じ文字列の候補があれば移動する)。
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
  let keys = Set::from_array([raw, name, kana])
  let entries = []
  for key in keys {
    entries.append(table.get_or_default(key, []))
  }
  for { candidate: added, position, } in entries {
    guard position is None else { continue }
    match candidates.search_by(known => known.text == added.text) {
      None => candidates.push(added)
      Some(i) => if candidates[i].description is None { candidates[i] = added }
    }
  }
  for { candidate: added, position, } in entries {
    guard position is Some(position) else { continue }
    let found = candidates.search_by(known => known.text == added.text)
    guard found != Some(0) else { continue }
    if found is Some(i) {
      ignore(candidates.remove(i))
    }
    candidates.insert(
      if position < candidates.length() {
        position
      } else {
        candidates.length()
      },
      added,
    )
  }
  {
    ..response,
    candidates: { first: candidates[0], rest: candidates[1:].to_owned(), },
  }
}

///|
/// 書式は symbols.tsv の先頭にある。
fn parse(text : String) -> Map[String, Array[Entry]] {
  let table : Map[String, Array[Entry]] = Map([])
  for line in text.split("\n") {
    if line == "" || line.has_prefix("#") {
      continue
    }
    let fields = line.split("\t").to_array()
    guard fields is [symbol, description, readings, .. position] &&
      position.length() <= 1 else {
      abort("symbols.tsv: \{line}")
    }
    let position = match position {
      [position] =>
        try @string.parse_int(position.to_string()) catch {
          _ => abort("symbols.tsv: \{line}")
        } noraise {
          position => Some(position)
        }
      _ => None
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
      table
      .get_or_init(reading.to_owned(), () => [])
      .push({ candidate, position, })
    }
  }
  table
}
