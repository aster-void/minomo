///|
/// 有効にするプラグイン。使わないプラグインは、この配列から外してビルドする。
pub fn plugins() -> Array[&@plugins.Plugin] {
  [
    // ImeSwitch が C-[ を Esc として受け取れるように、外側に置く
    @key_bindings.KeyBindings::new([
      ("C-h", @key_bindings.delete_before_cursor),
      ("C-m", @key_bindings.commit),
      ("C-[", @key_bindings.escape),
      ("Down", @key_bindings.next_candidate),
      ("Up", @key_bindings.previous_candidate),
      ("F6", @transliterate.hiragana),
      ("F7", @transliterate.katakana),
      ("F8", @transliterate.half_width_katakana),
      ("F9", @transliterate.reading),
      ("F10", @transliterate.as_typed),
    ]),
    @ime_switch.ImeSwitch::new(),
    // Punctuation は `/=` の `/` なども置き換えるので、Ligature を先に適用する
    @symbols.Ligature::{ },
    @symbols.Punctuation::{ },
    @spacing.SpaceScripts::{ },
    @spacing.SpaceUnits::{ },
  ]
}
