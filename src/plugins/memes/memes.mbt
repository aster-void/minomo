///|
/// 入力全体がネットミームの読みなら、その表記を候補の先頭に加える (`enka` → エンカ)。
/// 文の途中に打った語は、普通の語 (`演歌`) のことが多いので対象にしない。
struct Memes {
  /// 読みごとの表記。初めて変換するときに作る
  table : Lazy[Map[String, Array[String]]]
}

///|
pub fn Memes::new() -> Memes {
  { table: Lazy(() => parse(memes)), }
}

///|
pub impl @plugins.Plugin for Memes with fn on_convert(self, request, next~) {
  let response = next(request)
  guard request.purpose is (Live | Candidates) && at_start(request.left) else {
    return response
  }
  let kana = @romaji.to_kana(
    response.symbols.map(s => s.text).join("").to_array(),
  )
  let reading = kana.trim_end(chars="！？。").to_owned()
  let marks = kana[reading.length():]
  let found = self.table
    .force()
    .get_or_default(reading.replace_all(old="、", new=""), [])
    .map(text => @engine.Candidate::plain("\{text}\{marks}"))
  guard found is [first, .. others] else { return response }
  let rest = if request.purpose is Candidates {
    let known = [response.candidates.first, ..response.candidates.rest]
    [..others, ..known.filter(c => found.iter().all(f => f.text != c.text))]
  } else {
    response.candidates.rest
  }
  { ..response, candidates: { first, rest, }, }
}

///|
/// 左文脈の続きではなく、新しい文を打っているか
fn at_start(left : String) -> Bool {
  left.trim_end() != left ||
  left.iter().last() is (None | Some('。' | '！' | '？' | '!' | '?'))
}

///|
/// 書式は memes.tsv の先頭にある。
fn parse(text : String) -> Map[String, Array[String]] {
  let table = Map([])
  for line in text.split("\n") {
    if line == "" || line.has_prefix("#") {
      continue
    }
    guard line.split("\t").map(field => field.to_owned()).to_array()
      is [reading, first, .. others] &&
      !table.contains(reading) else {
      abort("memes.tsv: \{line}")
    }
    table[reading] = [first, ..others]
  }
  table
}
