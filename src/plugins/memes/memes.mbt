///|
/// 読みごとの表記。初めて変換するときに作る
let table : Lazy[Map[String, Array[String]]] = Lazy(() => parse(memes_tsv))

///|
/// 入力全体がネットミームの読みなら、その表記を候補の先頭に加える (`enka` → エンカ)。
/// 文の途中に打った語は、普通の語 (`演歌`) のことが多いので対象にしない。
pub let memes : @plugins.CandidateRule = CandidateRule((request, response) => {
  let { candidates, .. } = response
  guard at_start(request.left) else { return candidates }
  let kana = response.kana()
  let reading = kana.trim_end(chars="！？。").to_owned()
  let marks = kana[reading.length():]
  let found = table
    .force()
    .get_or_default(reading.replace_all(old="、", new=""), [])
  candidates.insert(
    0,
    found.map(text => @engine.Candidate::plain("\{text}\{marks}")),
  )
})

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
