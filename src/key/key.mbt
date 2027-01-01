///|
/// OS に依存しないキー。Shift と配列による違いは `Char` の文字に反映する (`A`・`?`)。
#derive(Eq, Debug)
pub(all) enum Key {
  /// 空白以外の文字。かな配列では、かなと `゛`・`゜`
  Char(Char)
  Space
  Enter
  Backspace
  Escape
  Up
  Down
  Tab
  /// ファンクションキー。1 から始まる
  F(Int32)
  Henkan
  Muhenkan
  ZenkakuHankaku
  /// フリック入力の「゛゜小」
  KanaModifier
  /// 「゛゜小」の右フリック。直前のかなを半濁音にする
  KanaSemivoiced
  /// Minomo が区別しないキー (Home・End など)
  Unknown
}

///|
#derive(Eq, Debug)
pub(all) struct Modifiers {
  shift : Bool
  control : Bool
  /// Alt・Super など、文字の入力に使わない修飾キーのどれか
  other : Bool
}

///|
pub let no_modifiers : Modifiers = {
  shift: false,
  control: false,
  other: false,
}

///|
pub fn Key::press(
  self : Key,
  control~ : Bool = false,
  shift~ : Bool = false,
) -> Press {
  { key: self, modifiers: { shift, control, other: false, }, }
}

///|
/// 押されたキー。修飾キー単独と、キーを離した通知は含まない。
#derive(Eq, Debug)
pub(all) struct Press {
  key : Key
  modifiers : Modifiers
}

///|
/// `C-h`・`S-Esc`・`F7`・`a` の形の表記
pub fn Press::name(self : Press) -> String {
  let { key, modifiers, } = self
  let name = match key {
    Char(c) => c.to_string()
    Space => "Space"
    Enter => "Enter"
    Backspace => "Backspace"
    Escape => "Esc"
    Up => "Up"
    Down => "Down"
    Tab => "Tab"
    F(n) => "F\{n}"
    Henkan => "Henkan"
    Muhenkan => "Muhenkan"
    ZenkakuHankaku => "Zenkaku_Hankaku"
    KanaModifier => "KanaModifier"
    KanaSemivoiced => "KanaSemivoiced"
    Unknown => "Unknown"
  }
  let shift = if modifiers.shift && !(key is Char(_)) { "S-" } else { "" }
  let control = if modifiers.control { "C-" } else { "" }
  let other = if modifiers.other { "M-" } else { "" }
  "\{other}\{control}\{shift}\{name}"
}
