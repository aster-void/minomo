///|
/// 入力全体が絵文字の読みの一部なら、その絵文字を候補の後ろに加える (`nekodesu` には加えない)。
struct Emoji {
  /// 初めて変換するときに作る
  readings : Lazy[Array[Reading]]
}

///|
priv struct Reading {
  kana : String
  candidate : @engine.Candidate
}

///|
pub fn Emoji::new() -> Emoji {
  { readings: Lazy(readings), }
}

///|
/// 同じ段階で一致したときに、先に出す順に並べる。
/// 多くの絵文字に共通する読み (`はた`・`かお`) では、その読みを名前に含む絵文字を、名前の短い順に先に出す。
/// ほかは、絵文字ごとの読みの中での位置が前のものを先に出す。
fn readings() -> Array[Reading] {
  let ranked = []
  for order, entry in entries() {
    let candidate = @engine.Candidate::{
      text: entry.text,
      description: Some(entry.description),
    }
    let name = entry.readings[0]
    for position, kana in entry.readings {
      let named = if name.contains(kana) {
        name.char_length()
      } else {
        @int.MAX_VALUE
      }
      ranked.push(
        (
          (named, position, kana.char_length(), order),
          Reading::{ kana, candidate, },
        ),
      )
    }
  }
  ranked.sort_by_key(entry => entry.0)
  ranked.map(entry => entry.1)
}

///|
const MAX_CANDIDATES : Int32 = 8

///|
pub impl @plugins.Plugin for Emoji with fn on_convert(self, request, next~) {
  let response = next(request)
  guard request.purpose is Candidates else { return response }
  let typed = @romaji.to_kana(
    response.symbols.map(s => s.text).join("").to_array(),
  )
  // 絵文字の読みは、すべて 2 文字以上
  guard typed.char_length() >= 2 else { return response }
  let { first, rest, } = response.candidates
  let known = Set::from_iter([first, ..rest].iter().map(c => c.text))
  let added = []
  for
    matches in [
      (kana : String) => kana == typed,
      kana => kana.has_prefix(typed),
      // 2 文字では、語の境目をまたいで一致するものが多い (`すし` と「ばす|しょうめん」)
      kana => typed.char_length() >= 3 && kana.contains(typed),
    ] {
    for reading in self.readings.force() {
      if added.length() == MAX_CANDIDATES {
        break
      }
      if matches(reading.kana) && known.insert_and_check(reading.candidate.text) {
        added.push(reading.candidate)
      }
    }
  }
  { ..response, candidates: { first, rest: [..rest, ..added], }, }
}
