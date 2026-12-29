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
fn to_half_width(text : String) -> String {
  let out = StringBuilder()
  for c in text {
    match half_widths.get(c) {
      Some(half) => out.write_string(half)
      None => out.write_char(c)
    }
  }
  out.to_string()
}
