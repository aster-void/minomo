///|
/// `from` から `to` までの文字を、`offset` だけ後ろの文字にする。
fn shift(text : String, from : Char, to : Char, offset : Int32) -> String {
  String::from_array(
    text
    .to_array()
    .map(c => {
      if c >= from && c <= to {
        (c.to_int() + offset).unsafe_to_char()
      } else {
        c
      }
    }),
  )
}

///|
fn katakana(text : String) -> String {
  shift(text, 'ぁ', 'ゖ', 0x60)
}

///|
fn full_width(text : String) -> String {
  shift(text, '!', '~', 0xfee0)
}

///|
let half_widths : Map[Char, String] = {
  let map = Map([])
  let add = (full : String, half : String, mark : String) => {
    let half = half.to_array()
    for i, c in full.to_array() {
      map[c] = "\{half[i]}\{mark}"
    }
  }
  add(
    "ァアィイゥウェエォオカキクケコサシスセソタチッツテトナニヌネノハヒフヘホマミムメモャヤュユョヨラリルレロワヲンー、。「」・！？",
    "ｧｱｨｲｩｳｪｴｫｵｶｷｸｹｺｻｼｽｾｿﾀﾁｯﾂﾃﾄﾅﾆﾇﾈﾉﾊﾋﾌﾍﾎﾏﾐﾑﾒﾓｬﾔｭﾕｮﾖﾗﾘﾙﾚﾛﾜｦﾝｰ､｡｢｣･!?",
    "",
  )
  add(
    "ガギグゲゴザジズゼゾダヂヅデドバビブベボヴ", "ｶｷｸｹｺｻｼｽｾｿﾀﾁﾂﾃﾄﾊﾋﾌﾍﾎｳ",
    "ﾞ",
  )
  add("パピプペポ", "ﾊﾋﾌﾍﾎ", "ﾟ")
  map
}

///|
/// 半角の無い文字はそのまま残す。
fn half_katakana(text : String) -> String {
  let out = StringBuilder()
  for c in text {
    match half_widths.get(c) {
      Some(half) => out.write_string(half)
      None => out.write_char(c)
    }
  }
  out.to_string()
}
