///|
/// キーと修飾キーの組み合わせ
priv struct Chord {
  /// X11 の keysym。どれかと一致すればよい
  keyvals : Array[Int32]
  modifiers : Int32
}

///|
fn Chord::parse(text : String) -> Chord {
  let mut modifiers = 0
  let mut name = text[:]
  for ;; {
    if name.strip_prefix("C-") is Some(rest) && rest != "" {
      modifiers = modifiers | @plugins.CONTROL_MASK
      name = rest
    } else if name.strip_prefix("S-") is Some(rest) && rest != "" {
      modifiers = modifiers | @plugins.SHIFT_MASK
      name = rest
    } else {
      break
    }
  }
  let keyvals = match name.to_array() {
    // Caps Lock が有効なときは大文字が届く
    ['a'..<='z' as c] => [c.to_int(), c.to_ascii_uppercase().to_int()]
    ['!'..<='~' as c] if !c.is_ascii_alphabetic() => [c.to_int()]
    ['F', '1'..<='9' as n] => [0xffbe + n.to_int() - '1'.to_int()]
    ['F', '1', '0'..<='2' as n] => [0xffc7 + n.to_int() - '0'.to_int()]
    // 通常のキーとテンキー
    ['U', 'p'] => [0xff52, 0xff97]
    ['D', 'o', 'w', 'n'] => [0xff54, 0xff99]
    _ => abort("キーの表記を解釈できない: \{text}")
  }
  { keyvals, modifiers, }
}

///|
fn Chord::matches(self : Chord, event : @plugins.KeyEvent) -> Bool {
  self.keyvals.contains(event.keyval) &&
  (event.modifiers & (@plugins.SHIFT_MASK | @plugins.SHORTCUT_MASK)) ==
  self.modifiers
}
