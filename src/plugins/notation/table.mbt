///|
/// `綴り<TAB>置き換え後` の表。表の誤りは、起動時に abort する。
fn parse_table(text : String) -> Map[String, String] {
  let table = Map([])
  for line in text.split("\n") {
    if line == "" || line.has_prefix("#") {
      continue
    }
    guard line.split_once("\t") is Some((name, value)) else {
      abort("記号の表: \{line}")
    }
    table[name.to_owned()] = parse_value(value.to_owned())
  }
  table
}

///|
/// 見えない文字は、空白区切りの `U+XXXX` で書いてある。
fn parse_value(value : String) -> String {
  guard value.has_prefix("U+") else { return value }
  let out = StringBuilder()
  for code in value.split(" ") {
    guard code.strip_prefix("U+") is Some(digits) &&
      parse_code(digits, 16) is Some(c) else {
      abort("記号の表: \{value}")
    }
    out.write_char(c)
  }
  out.to_string()
}

///|
fn parse_code(digits : StringView, base : Int32) -> Char? {
  let mut code = 0
  if digits == "" {
    return None
  }
  for c in digits {
    let digit = match c {
      '0'..<='9' => c.to_int() - '0'.to_int()
      'a'..<='f' if base == 16 => c.to_int() - 'a'.to_int() + 10
      'A'..<='F' if base == 16 => c.to_int() - 'A'.to_int() + 10
      _ => return None
    }
    code = code * base + digit
    if code > 0x10FFFF {
      return None
    }
  }
  code.to_char()
}
