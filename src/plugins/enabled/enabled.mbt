///|
/// 有効にするプラグイン。使わないプラグインは、この配列から外してビルドする。
pub fn plugins() -> Array[&@plugins.Plugin] {
  let ime_switch = @ime_switch.ImeSwitch::new()
  [
    @key_bindings.KeyBindings::new([
      ("Henkan", ime_switch.turn_on()),
      ("Muhenkan", ime_switch.turn_off()),
      ("Zenkaku_Hankaku", ime_switch.toggle()),
      // 割り当てない Esc は、未確定文字列を破棄する
      ("Esc", ime_switch.leave()),
      ("S-Esc", ime_switch.leave()),
      ("C-[", ime_switch.leave()),
      ("C-h", @key_bindings.delete_before_cursor),
      ("C-m", @key_bindings.commit),
      ("Down", @key_bindings.next_candidate),
      ("Up", @key_bindings.previous_candidate),
      ("F6", @transliterate.hiragana),
      ("F7", @transliterate.katakana),
      ("F8", @transliterate.half_width_katakana),
      ("F9", @transliterate.reading),
      ("F10", @transliterate.as_typed),
    ]),
    ime_switch,
    // Punctuation は `/=` の `/` なども置き換えるので、Ligature を先に適用する
    @symbols.Ligature::{ },
    @symbols.Punctuation::{ },
    @spacing.SpaceScripts::{ },
    @spacing.SpaceUnits::{ },
  ]
}
