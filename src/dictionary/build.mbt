///|
/// 辞書の材料。すべてファイルの内容。
pub(all) struct Sources {
  /// Mozc の dictionary0*.txt (読み・左品詞・右品詞・コスト・表記)
  words : Array[String]
  /// Mozc の connection_single_column.txt
  connections : String
  /// Mozc の id.def
  parts : String
  /// 1 行に 1 語の英単語
  english : Array[String]
  /// 除く語 (読み・表記)
  excluded : String
}

///|
/// 英単語の生起コスト。Mozc の単位 (-500 log 確率) で、頻度によらず一律。
///
/// Stack Overflow の頻度から決めた値より正解が多かった。高くすると英単語がローマ字の読みに負け、
/// 3000 まで下げると英単語が日本語の文に割り込む。
const ENGLISH_COST : Int32 = 4000

///|
fn lines(text : String) -> Iter[StringView] {
  text.split("\n").filter(line => line != "" && !line.has_prefix("#"))
}

///|
fn int(text : StringView) -> Int32 raise {
  @string.parse_int(text)
}

///|
/// 日本語の語の見出しに使える文字。ほかの文字を含む見出しは、打鍵から作れない。
fn is_reading(key : StringView) -> Bool {
  key.iter().all(c => c is ('ぁ'..<='ゖ' | 'ー' | '、' | '。' | '・'))
}

///|
/// 英単語が打鍵されたときにエンジンが受け取る記号列 (`Node.js` → `node。js`)
fn english_key(word : StringView) -> String {
  @preprocess.preprocess(word.to_owned().to_lower())
}

///|
pub fn build(sources : Sources) -> Bytes raise {
  let part : Map[String, Int32] = Map([])
  for line in lines(sources.parts) {
    guard line.split_once(" ") is Some((id, name)) else {
      fail("id.def: \{line}")
    }
    part[name.to_owned()] = int(id)
  }
  fn id(name : String) -> Int32 raise {
    match part.get(name) {
      Some(id) => id
      None => fail("id.def に無い品詞: \{name}")
    }
  }
  let noun = id("名詞,一般,*,*,*,*,*")
  let excluded = Set::from_iter(lines(sources.excluded).map(l => l.to_owned()))
  let rows : Array[(String, Int32, Int32, Int32, String)] = []
  for file in sources.words {
    for line in lines(file) {
      guard line.split("\t").to_array() is [key, left, right, cost, surface, ..] else {
        fail("Mozc の辞書: \{line}")
      }
      if is_reading(key) && !excluded.contains("\{key}\t\{surface}") {
        rows.push(
          (key.to_owned(), int(left), int(right), int(cost), surface.to_owned()),
        )
      }
    }
  }
  let english_parts = [
    noun,
    id("名詞,固有名詞,一般,*,*,*,*"),
    id("名詞,サ変接続,*,*,*,*,*"),
  ]
  let english : Map[String, StringView] = Map([])
  for file in sources.english {
    for word in lines(file) {
      let key = english_key(word)
      if english.get(key) is Some(other) {
        fail("英単語の重複: \{other} と \{word}")
      }
      english[key] = word
      for part in english_parts {
        rows.push(
          ("\{ENGLISH}\{key}", part, part, ENGLISH_COST, word.to_owned()),
        )
      }
    }
  }
  rows.sort_by((a, b) => {
    // `Dictionary::advance` が引く順序。`compare` は長さを先に比べる
    let order = a.0.lexical_compare(b.0)
    if order != 0 {
      order
    } else {
      (a.3, a.1, a.2, a.4).compare((b.3, b.1, b.2, b.4))
    }
  })
  let key_offsets = Buffer()
  let first_tokens = Buffer()
  let surface_offsets = Buffer()
  let tokens = Buffer()
  let key_text = Buffer()
  let surface_text = Buffer()
  let mut keys = 0
  for i, row in rows {
    let (key, left, right, cost, surface) = row
    if i == 0 || rows[i - 1].0 != key {
      key_offsets.write_int_le(key_text.length() / 2)
      first_tokens.write_int_le(i)
      key_text.write_string_utf16le(key)
      keys += 1
    }
    surface_offsets.write_int_le(surface_text.length() / 2)
    surface_text.write_string_utf16le(surface)
    write_u16(tokens, left)
    write_u16(tokens, right)
    write_u16(tokens, cost)
  }
  key_offsets.write_int_le(key_text.length() / 2)
  first_tokens.write_int_le(rows.length())
  surface_offsets.write_int_le(surface_text.length() / 2)
  let connections = Buffer()
  let mut parts = 0
  let mut count = 0
  for i, line in lines(sources.connections).to_array() {
    if i == 0 {
      parts = int(line)
    } else {
      write_u16(connections, int(line))
      count += 1
    }
  }
  guard count == parts * parts else {
    fail("連接表の大きさが合わない")
  }
  let out = Buffer()
  for
    n in [
      MAGIC,
      keys,
      rows.length(),
      parts,
      noun,
      id("名詞,数,アラビア数字,*,*,*,*"),
      id("記号,アルファベット,*,*,*,*,*"),
      id("記号,一般,*,*,*,*,*"),
    ] {
    out.write_int_le(n)
  }
  for
    section in [
      key_offsets, first_tokens, surface_offsets, tokens, connections, key_text,
      surface_text,
    ] {
    out.write_bytesview(section.to_bytes()[:])
  }
  out.to_bytes()
}

///|
fn write_u16(buffer : Buffer, n : Int32) -> Unit raise {
  guard n is (0..<=0xFFFF) else { fail("16 ビットに収まらない: \{n}") }
  buffer.write_uint16_le(n.to_uint16())
}
