///|
fn lines(text : String) -> Iter[StringView] {
  text.split("\n").filter(line => line != "")
}

///|
fn int(text : StringView) -> Int32 raise {
  @string.parse_int(text)
}

///|
/// dictionary0*.txt (読み・左品詞・右品詞・コスト・表記)
pub fn words(text : String) -> Array[@dictionary.Word] raise {
  let words = []
  for line in lines(text) {
    guard line.split("\t").to_array()
      is [reading, left, right, cost, surface, ..] else {
      fail("Mozc の辞書: \{line}")
    }
    words.push(@dictionary.Word::{
      reading: reading.to_owned(),
      token: {
        left: PartOfSpeech(int(left)),
        right: PartOfSpeech(int(right)),
        cost: int(cost),
        surface: surface.to_owned(),
      },
    })
  }
  words
}

///|
/// id.def
pub fn parts(text : String) -> Map[String, @dictionary.PartOfSpeech] raise {
  let parts : Map[String, @dictionary.PartOfSpeech] = Map([])
  for line in lines(text) {
    guard line.split_once(" ") is Some((id, name)) else {
      fail("id.def: \{line}")
    }
    parts[name.to_owned()] = PartOfSpeech(int(id))
  }
  parts
}

///|
/// connection_single_column.txt (1 行目は品詞の数)
pub fn connections(text : String) -> @dictionary.Connections raise {
  let numbers = []
  for line in lines(text) {
    numbers.push(int(line))
  }
  guard numbers is [size, .. costs] else { fail("連接表が空") }
  { size, costs: costs.to_owned(), }
}
