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
/// Mod1 (Alt)・Mod4・Super・Hyper・Meta
const OTHER_MASK : Int32 = (1 << 3) |
  (1 << 6) |
  (1 << 26) |
  (1 << 27) |
  (1 << 28)

///|
/// X11 の keysym と IBus の修飾キーのビットを解釈する。キーを離した通知と、修飾キー単独・メディアキーは None。
fn read_press(keysym : Int32, state : Int32) -> @key.Press? {
  // IBUS_RELEASE_MASK
  if (state & (1 << 30)) != 0 {
    return None
  }
  let key : @key.Key = match keysym {
    // 修飾キー・ロックキー単独
    0xffe1..<=0xffee | 0xfe01..<=0xfe13 | 0xff7e | 0xff7f => return None
    // XF86 のメディアキー
    0x1008fe01..<=0x1008ffff => return None
    0x20 => Space
    0x21..<=0x7e => Char(keysym.unsafe_to_char())
    KANA_KEYSYM..<=0x4df => Char(kana_keys[keysym - KANA_KEYSYM])
    // テンキーの記号と数字 (keysym の下位 7 bit が ASCII)
    0xffaa..<=0xffb9 => Char((keysym - 0xff80).unsafe_to_char())
    0xff0d | 0xff8d => Enter
    0xff08 => Backspace
    0xff1b => Escape
    // 通常のキーとテンキー
    0xff52 | 0xff97 => Up
    0xff54 | 0xff99 => Down
    // 多くの配列で、Shift+Tab は XK_ISO_Left_Tab になる
    0xff09 | 0xfe20 => Tab
    0xffbe..<=0xffc9 => F(keysym - 0xffbe + 1)
    0xff23 => Henkan
    0xff22 => Muhenkan
    0xff2a => ZenkakuHankaku
    _ => Unknown
  }
  Some({
    key,
    modifiers: {
      shift: (state & 1) != 0,
      control: (state & (1 << 2)) != 0,
      other: (state & OTHER_MASK) != 0,
    },
  })
}
