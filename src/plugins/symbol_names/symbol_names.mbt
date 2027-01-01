///|
/// 読みごとの記号。初めて変換するときに作る
let table : Lazy[Map[String, Array[Entry]]] = Lazy(() => parse(symbols))

///|
/// `position` は、候補の中の位置 (0 が第 1 候補)。None なら後ろに加える
priv struct Entry {
  candidate : @engine.Candidate
  position : Int32?
}

///|
/// 入力全体が記号の読み (`mugendai`) か英語名 (`em-dash`) なら、その記号を候補に加える。
pub let symbol_names : @plugins.CandidateRule = CandidateRule((
  request,
  response,
) => {
  let raw = request.typed()
  // 記号だけの打鍵 (`-`) は、`-` を除くと空文字列になる
  let name = raw.to_lower().replace_all(old="-", new="")
  let table = table.force()
  let entries = Set::from_array([raw, name, response.kana()])
    .iter()
    .flat_map(key => table.get_or_default(key, []).iter())
    .to_array()
  let last = entries.iter().filter(entry => entry.position is None)
  let candidates = response.candidates.append(
    last.map(entry => entry.candidate).to_array(),
  )
  entries.fold(init=candidates, (candidates, entry) => {
    match entry.position {
      Some(position) => candidates.insert(position, [entry.candidate])
      None => candidates
    }
  })
})

///|
/// 書式は symbols.tsv の先頭にある。
fn parse(text : String) -> Map[String, Array[Entry]] {
  let table : Map[String, Array[Entry]] = Map([])
  for line in text.split("\n") {
    if line == "" || line.has_prefix("#") {
      continue
    }
    let fields = line.split("\t").to_array()
    guard fields is [symbol, description, readings] else {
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
      let (reading, position) = match reading {
        [.. reading, '@', '1'..<='9' as n] =>
          (reading, Some(n.to_int() - '0'.to_int()))
        _ => (reading, None)
      }
      table
      .get_or_init(reading.to_owned(), () => [])
      .push({ candidate, position, })
    }
  }
  table
}
