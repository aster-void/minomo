///|
/// キーと修飾キーの組み合わせ
priv struct Chord {
  /// 英字は小文字
  key : @key.Key
  control : Bool
  /// None なら、Shift の有無を区別しない
  shift : Bool?
}

///|
fn Chord::parse(text : String) -> Chord {
  let mut control = false
  let mut shift = false
  let mut name = text[:]
  for ;; {
    if name.strip_prefix("C-") is Some(rest) && rest != "" {
      control = true
      name = rest
    } else if name.strip_prefix("S-") is Some(rest) && rest != "" {
      shift = true
      name = rest
    } else {
      break
    }
  }
  let key : @key.Key = match name {
    "Esc" => Escape
    "Muhenkan" => Muhenkan
    "Henkan" => Henkan
    "Zenkaku_Hankaku" => ZenkakuHankaku
    "Up" => Up
    "Down" => Down
    "Tab" => Tab
    "KanaModifier" => KanaModifier
    "KanaSemivoiced" => KanaSemivoiced
    _ =>
      match name.to_array() {
        ['a'..<='z' as c] => Char(c)
        // Shift が必要かどうかは配列によって違い、文字に反映されている
        ['!'..<='~' as c] if !c.is_ascii_alphabetic() && !shift =>
          return { key: Char(c), control, shift: None, }
        ['F', '1'..<='9' as n] => F(n.to_int() - '0'.to_int())
        ['F', '1', '0'..<='2' as n] => F(10 + n.to_int() - '0'.to_int())
        _ => abort("キーの表記を解釈できない: \{text}")
      }
  }
  { key, control, shift: Some(shift), }
}

///|
fn Chord::matches(self : Chord, press : @key.Press) -> Bool {
  let { key, modifiers, } = press
  let key = match key {
    // Caps Lock が有効なときは大文字が届く
    Char(c) => @key.Char(c.to_ascii_lowercase())
    key => key
  }
  key == self.key &&
  modifiers.control == self.control &&
  !modifiers.other &&
  self.shift.map_or(true, shift => shift == modifiers.shift)
}
