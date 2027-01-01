///|
/// 初めて変換するときに作る
let gyaru : Lazy[Map[Char, Array[String]]] = Lazy(() => parse_gyaru(gyaru_tsv))

///|
fn parse_gyaru(text : String) -> Map[Char, Array[String]] {
  let table : Map[Char, Array[String]] = Map([])
  for line in text.split("\n") {
    if line == "" || line.has_prefix("#") {
      continue
    }
    let fields = line.split("\t").map(s => s.to_owned()).to_array()
    guard fields is [key, .. variants] && key.char_length() == 1 else {
      abort("gyaru.tsv: \{line}")
    }
    table[key.get_char(0).unwrap()] = variants.to_owned()
  }
  table
}

///|
const STYLE_COUNT : Int32 = 13

///|
fn styled_letter(c : Char, style : Int32) -> Char? {
  let exception = match (style, c) {
    (1, 'h') => Some(0x210E)
    (3, 'B') => Some(0x212C)
    (3, 'E') => Some(0x2130)
    (3, 'F') => Some(0x2131)
    (3, 'H') => Some(0x210B)
    (3, 'I') => Some(0x2110)
    (3, 'L') => Some(0x2112)
    (3, 'M') => Some(0x2133)
    (3, 'R') => Some(0x211B)
    (3, 'e') => Some(0x212F)
    (3, 'g') => Some(0x210A)
    (3, 'o') => Some(0x2134)
    (5, 'C') => Some(0x212D)
    (5, 'H') => Some(0x210C)
    (5, 'I') => Some(0x2111)
    (5, 'R') => Some(0x211C)
    (5, 'Z') => Some(0x2128)
    (6, 'C') => Some(0x2102)
    (6, 'H') => Some(0x210D)
    (6, 'N') => Some(0x2115)
    (6, 'P') => Some(0x2119)
    (6, 'Q') => Some(0x211A)
    (6, 'R') => Some(0x211D)
    (6, 'Z') => Some(0x2124)
    _ => None
  }
  match exception {
    Some(code) => Some(code.unsafe_to_char())
    None => {
      let (upper, lower) = match style {
        0 => (0x1D400, 0x1D41A)
        1 => (0x1D434, 0x1D44E)
        2 => (0x1D468, 0x1D482)
        3 => (0x1D49C, 0x1D4B6)
        4 => (0x1D4D0, 0x1D4EA)
        5 => (0x1D504, 0x1D51E)
        6 => (0x1D538, 0x1D552)
        7 => (0x1D56C, 0x1D586)
        8 => (0x1D5A0, 0x1D5BA)
        9 => (0x1D5D4, 0x1D5EE)
        10 => (0x1D608, 0x1D622)
        11 => (0x1D63C, 0x1D656)
        12 => (0x1D670, 0x1D68A)
        _ => return None
      }
      if c is ('A'..<='Z') {
        Some((upper + c.to_int() - 'A'.to_int()).unsafe_to_char())
      } else if c is ('a'..<='z') {
        Some((lower + c.to_int() - 'a'.to_int()).unsafe_to_char())
      } else {
        None
      }
    }
  }
}

///|
/// 英字 1 文字だけの打鍵に、ギャル文字とスタイルド英字の候補を加える。
/// かなとしても読める打鍵 (`a`) では、日本語の候補の後ろに加える。
pub let letter_styles : @plugins.CandidateRule = CandidateRule((
  request,
  response,
) => {
  let { candidates, .. } = response
  let typed = request.typed().to_array()
  guard typed is ['A'..<='Z' | 'a'..<='z' as c] else { return candidates }
  let styles = gyaru.force().get_or_default(c.to_ascii_uppercase(), []).copy()
  for style in 0..<STYLE_COUNT {
    if styled_letter(c, style) is Some(styled) {
      styles.push(styled.to_string())
    }
  }
  let styles = styles.map(@engine.Candidate::plain)
  if @romaji.is_kana(typed) {
    candidates.append(styles)
  } else {
    candidates.insert(1, styles)
  }
})
