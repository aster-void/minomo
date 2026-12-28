///|
/// 日本語の語
pub(all) struct Word {
  reading : String
  token : Token
}

///|
/// 辞書の材料
pub(all) struct Sources {
  words : Array[Word]
  connections : Connections
  /// Mozc の id.def の品詞の名前と番号
  parts : Map[String, PartOfSpeech]
  english : Array[String]
  /// 除く語 (読み・表記)
  excluded : Array[(String, String)]
}

///|
/// 連接表。`costs` は `size` 行 `size` 列で、行が左の語の右品詞。
pub(all) struct Connections {
  size : Int32
  costs : Array[Int32]
}

///|
/// 英単語の生起コスト。Mozc の単位 (-500 log 確率) で、頻度によらず一律。
///
/// Stack Overflow の頻度から決めた値より正解が多かった。高くすると英単語がローマ字の読みに負け、
/// 3000 まで下げると英単語が日本語の文に割り込む。
const ENGLISH_COST : Int32 = 4000

///|
/// 日本語の語の見出しに使える文字。ほかの文字を含む見出しは、打鍵から作れない。
fn is_reading(key : String) -> Bool {
  key.iter().all(c => c is ('ぁ'..<='ゖ' | 'ー' | '、' | '。' | '・'))
}

///|
/// `preprocess` は、打鍵からエンジンに渡す記号列を作る関数。英単語の見出しを、エンジンが受け取る記号列に揃える (`Node.js` → `node。js`)。
pub fn build(sources : Sources, preprocess : (String) -> String) -> Bytes raise {
  fn id(name : String) -> Int32 raise {
    match sources.parts.get(name) {
      Some(id) => id.0
      None => fail("無い品詞: \{name}")
    }
  }
  let noun = id("名詞,一般,*,*,*,*,*")
  let excluded = Set::from_iter(sources.excluded.iter())
  let rows : Array[(String, Int32, Int32, Int32, String)] = []
  for word in sources.words {
    let { reading, token: { left, right, cost, surface, }, } = word
    if is_reading(reading) && !excluded.contains((reading, surface)) {
      rows.push((reading, left.0, right.0, cost, surface))
    }
  }
  let english_parts = [
    noun,
    id("名詞,固有名詞,一般,*,*,*,*"),
    id("名詞,サ変接続,*,*,*,*,*"),
  ]
  let english : Map[String, String] = Map([])
  for word in sources.english {
    let key = preprocess(word.to_lower())
    if english.get(key) is Some(other) {
      fail("英単語の重複: \{other} と \{word}")
    }
    english[key] = word
    for part in english_parts {
      rows.push(("\{ENGLISH}\{key}", part, part, ENGLISH_COST, word))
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
  let { size, costs, } = sources.connections
  guard costs.length() == size * size else {
    fail("連接表の大きさが合わない")
  }
  let connections = Buffer()
  for cost in costs {
    write_u16(connections, cost)
  }
  let out = Buffer()
  for
    n in [
      MAGIC,
      keys,
      rows.length(),
      size,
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
