///|
/// IBus のキーイベントを解釈する。None は、`core` に渡さずアプリに渡すイベント。
fn read_key(keyval : Int32, state : Int32) -> @core.Key? {
  // IBUS_RELEASE_MASK
  if (state & (1 << 30)) != 0 {
    return None
  }
  match keyval {
    // 修飾キー・ロックキー単独
    0xffe1..<=0xffee | 0xfe01..<=0xfe13 | 0xff7e | 0xff7f => return None
    // XF86 のメディアキー
    0x1008fe01..<=0x1008ffff => return None
    _ => ()
  }
  // Control, Mod1 (Alt), Mod4, Super, Hyper, Meta
  let shortcut = (1 << 2) |
    (1 << 3) |
    (1 << 6) |
    (1 << 26) |
    (1 << 27) |
    (1 << 28)
  if (state & shortcut) != 0 {
    return Some(Other)
  }
  Some(
    match keyval {
      0x20 => Space
      0x21..<=0x7e => Char(keyval.unsafe_to_char())
      // テンキーの記号と数字 (keysym の下位 7 bit が ASCII)
      0xffaa..<=0xffb9 => Char((keyval - 0xff80).unsafe_to_char())
      0xff0d | 0xff8d => Enter
      0xff08 => Backspace
      0xff1b => Escape
      _ => Other
    },
  )
}
