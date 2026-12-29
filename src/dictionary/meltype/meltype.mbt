///|
/// Meltype の語の辞書 (dictionaries/words/*.txt) から取り出した語
pub(all) struct Words {
  words : Array[@dictionary.Word]
  english : Array[String]
}

///|
const COST : Int32 = 5000

///|
/// 同じ読みの別の語に譲る読みと、英字を含む表記
const RARE_COST : Int32 = 7000

///|
const SYMBOL_COST : Int32 = 11000

///|
/// 書式と印の意味は、Meltype の src/Meltype.Core/Libraries/Lexicon/WordDictionary.cs と dictionaries/words/AGENTS.md にある。
///
/// 同じ語が複数のファイルにあれば、コストの低いほうを使う。大文字と小文字だけが違う英単語 (`UNIX`・`Unix`) は、先にあるほうを使う。
/// 知らない品詞・印はエラーにする。
pub fn parse(
  files : Array[String],
  parts : Map[String, @dictionary.PartOfSpeech],
) -> Words raise {
  let words : Map[(String, String), @dictionary.Word] = Map([])
  let english : Map[String, String] = Map([])
  for file in files {
    for line in file.split("\n") {
      // 表記が `#` で始まる語がある
      if line == "" || line == "#" || line.has_prefix("# ") {
        continue
      }
      let { surface, class, spelling, variant, readings, } = entry(line)
      if spelling is Some(spelling) &&
        is_english(spelling, surface, readings) &&
        !english.contains(spelling.text) {
        english[spelling.text] = surface
      }
      guard part_name(class) is Some(name) && !variant else { continue }
      guard parts.get(name) is Some(part) else { fail("無い品詞: \{name}") }
      for reading in readings {
        // 表記と違う内容の読みは、打鍵と対応しない文字列を確定させる
        if reading.shortened || reading.misspelled {
          continue
        }
        let cost = if class == "SYMBOL" {
          SYMBOL_COST
        } else if reading.rare ||
          surface.iter().any(c => c.is_ascii_alphabetic()) {
          RARE_COST
        } else {
          COST
        }
        let key = (reading.text, surface)
        if words.get(key) is Some(other) && other.token.cost <= cost {
          continue
        }
        words[key] = {
          reading: reading.text,
          token: { left: part, right: part, cost, surface, },
        }
      }
    }
  }
  { words: words.values().to_array(), english: english.values().to_array(), }
}

///|
/// 小文字で打つ綴りのうち、英単語の一覧に入れるもの。ローマ字として読める綴りは日本語の変換を妨げるので、`dictionary/english/` で選んで入れる。
/// `arch` (Arch Linux) のように表記と違う綴りは、打鍵に無い文字を確定させるので入れない。
/// 読みがどれも RARE の語 (医療の略語など) は、Meltype と同じく綴りも RARE とみなす。1 文字の綴りは、打ちかけのローマ字と区別できない。
fn is_english(
  spelling : Spelling,
  surface : String,
  readings : Array[Reading],
) -> Bool {
  !spelling.rare &&
  (readings is [] || readings.iter().any(r => !r.rare)) &&
  spelling.text.length() > 1 &&
  spelling.text == surface.to_lower() &&
  @romaji.read(spelling.text.to_array()).any(unit => {
    unit.is_rare || unit.kana.iter().any(c => c.is_ascii_alphabetic())
  })
}

///|
/// Mozc の id.def の品詞。活用する語は、活用形ごとの語が要るので扱わない。
fn part_name(class : String) -> String? raise {
  match class {
    "NOUN" | "SYMBOL" => Some("名詞,一般,*,*,*,*,*")
    "PROPER_NOUN" => Some("名詞,固有名詞,一般,*,*,*,*")
    "SURU_NOUN" => Some("名詞,サ変接続,*,*,*,*,*")
    "NUMBER" => Some("名詞,数,*,*,*,*,*")
    "INTERJECTION" => Some("感動詞,*,*,*,*,*,*")
    "ADJ_I" => None
    _ if class.has_prefix("VERB_") => None
    _ => fail("知らない CLASS: \{class}")
  }
}

///|
priv struct Entry {
  surface : String
  class : String
  spelling : Spelling?
  variant : Bool
  readings : Array[Reading]
}

///|
priv struct Spelling {
  text : String
  rare : Bool
}

///|
priv struct Reading {
  text : String
  rare : Bool
  shortened : Bool
  misspelled : Bool
}

///|
fn entry(line : StringView) -> Entry raise {
  guard line.split("\t").to_array() is [surface, .. fields] else {
    fail("Meltype の辞書: \{line}")
  }
  let mut class = None
  let mut spelling = None
  let mut variant = false
  let readings = []
  for field in fields {
    match field.split(" ").map(s => s.to_owned()).to_array() {
      ["CLASS", name] => class = Some(name)
      // 綴りは空白を含むことがある (`louis vuitton`)
      ["SPELLING", .. words, "RARE"] =>
        spelling = Some(Spelling::{ text: words.join(" "), rare: true, })
      ["SPELLING", .. words] =>
        spelling = Some(Spelling::{ text: words.join(" "), rare: false, })
      ["VARIANT"] => variant = true
      ["READING", text, .. flags] => {
        for flag in flags {
          guard flag is ("RARE" | "SHORTENED" | "MISSPELLED") else {
            fail("知らない印: \{line}")
          }
        }
        readings.push(Reading::{
          text,
          rare: flags.contains("RARE"),
          shortened: flags.contains("SHORTENED"),
          misspelled: flags.contains("MISSPELLED"),
        })
      }
      _ => fail("Meltype の辞書: \{line}")
    }
  }
  guard class is Some(class) else { fail("CLASS が無い: \{line}") }
  { surface: surface.to_owned(), class, spelling, variant, readings, }
}
