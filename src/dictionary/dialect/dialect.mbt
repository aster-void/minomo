///|
/// dictionary/ の dialect.txt・notation.txt・memes.txt・colloquial.txt の語。書式は dialect.txt の先頭にある。
pub fn words(
  text : String,
  parts : Map[String, @dictionary.PartOfSpeech],
) -> Array[@dictionary.Word] raise {
  let part = name => {
    guard parts.get(name) is Some(part) else { fail("無い品詞: \{name}") }
    part
  }
  let words = []
  let mut group = None
  for line in text.split("\n") {
    if line == "" || line.has_prefix("#") {
      continue
    }
    if line.strip_prefix("@") is Some(header) {
      guard header.split("\t").map(field => field.to_owned()).to_array()
        is [left, right, cost] else {
        fail("品詞: \{line}")
      }
      group = Some((part(left), part(right), @string.parse_int(cost)))
      continue
    }
    guard group is Some((left, right, cost)) else {
      fail("語の前に品詞が無い: \{line}")
    }
    for word in line.split(" ") {
      let (reading, surface) = match word.split_once("/") {
        Some((reading, surface)) => (reading, surface)
        None => (word, word)
      }
      words.push(@dictionary.Word::{
        reading: reading.to_owned(),
        token: { left, right, cost, surface: surface.to_owned(), },
      })
    }
  }
  words
}
