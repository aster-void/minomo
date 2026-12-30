///|
/// 同じ読みの、2 つの変換の違う所
#derive(Eq, Debug)
priv struct Difference {
  /// 違う所の前までの、zenz に渡す文
  before : String
  reading : String
  texts : (String, String)
}

///|
/// 違う所に、日本語でない語か、読みの違う語があれば None。`spoken` は、zenz に渡す語の表記
fn Difference::between(
  a : ArrayView[Edge],
  b : ArrayView[Edge],
  spoken : (Edge) -> String,
) -> Difference? {
  let is_same = (a : Edge, b : Edge) => {
    a.end == b.end && a.token.surface == b.token.surface
  }
  let mut before = ""
  let mut rest = (a, b)
  while rest is ([a, .. rest_a], [b, .. rest_b]) && is_same(a, b) {
    before = "\{before}\{spoken(a)}"
    rest = (rest_a, rest_b)
  }
  while rest is ([.. rest_a, a], [.. rest_b, b]) && is_same(a, b) {
    rest = (rest_a, rest_b)
  }
  let (a, b) = rest
  let reading = (words : ArrayView[Edge]) => {
    words.iter().map(word => word.reading).join("")
  }
  let text = (words : ArrayView[Edge]) => {
    words.iter().map(word => word.token.surface).join("")
  }
  guard [..a, ..b].iter().all(word => word.kind is Japanese) &&
    reading(a) == reading(b) &&
    text(a) != text(b) else {
    return None
  }
  Some({ before, reading: reading(a), texts: (text(a), text(b)), })
}
