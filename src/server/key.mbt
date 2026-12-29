///|
/// OS のかな配列が送る文字。keysym の `KANA_KEYSYM` (XK_kana_fullstop) から、この順に並ぶ。
pub let kana_keys : ReadOnlyArray[Char] = [
  '。', '「', '」', '、', '・', 'を', 'ぁ', 'ぃ', 'ぅ', 'ぇ', 'ぉ', 'ゃ',
  'ゅ', 'ょ', 'っ', 'ー', 'あ', 'い', 'う', 'え', 'お', 'か', 'き', 'く',
  'け', 'こ', 'さ', 'し', 'す', 'せ', 'そ', 'た', 'ち', 'つ', 'て', 'と',
  'な', 'に', 'ぬ', 'ね', 'の', 'は', 'ひ', 'ふ', 'へ', 'ほ', 'ま', 'み',
  'む', 'め', 'も', 'や', 'ゆ', 'よ', 'ら', 'り', 'る', 'れ', 'ろ', 'わ',
  'ん', '゛', '゜',
]

///|
pub const KANA_KEYSYM : Int32 = 0x4a1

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
  if (state & @plugins.SHORTCUT_MASK) != 0 {
    return Some(Other)
  }
  Some(
    match keyval {
      0x20 => Space
      0x21..<=0x7e => Char(keyval.unsafe_to_char())
      KANA_KEYSYM..<=0x4df => Char(kana_keys[keyval - KANA_KEYSYM])
      // テンキーの記号と数字 (keysym の下位 7 bit が ASCII)
      0xffaa..<=0xffb9 => Char((keyval - 0xff80).unsafe_to_char())
      0xff0d | 0xff8d => Enter
      0xff08 => Backspace
      0xff1b => Escape
      _ => Other
    },
  )
}
