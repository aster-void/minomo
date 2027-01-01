///|
test "候補を加える位置と、同じ文字列の候補の扱い" {
  let known = @engine.Candidates::plain("甲", ["乙", "→"])
  let arrow = @engine.Candidate::{
    text: "→",
    description: Some("右矢印"),
  }
  let texts = (candidates : @engine.Candidates) => {
    [candidates.first, ..candidates.rest].map(c => {
      "\{c.text}\{c.description.unwrap_or("")}"
    })
  }
  assert_eq(texts(known.insert(1, [arrow])), ["甲", "→右矢印", "乙"])
  assert_eq(texts(known.insert(0, [arrow])), ["→右矢印", "甲", "乙"])
  assert_eq(texts(known.insert(9, [arrow])), ["甲", "乙", "→右矢印"])
  assert_eq(texts(known.append([arrow, @engine.Candidate::plain("丙")])), [
    "甲", "乙", "→右矢印", "丙",
  ])
}
