///|
/// 有効にするプラグイン。使わないプラグインは、この配列から外してビルドする。
pub fn plugins() -> Array[&@plugins.Plugin] {
  [
    @ime_switch.ImeSwitch::new(),
    @transliterate.Transliterate::{ },
    @candidate_keys.CandidateKeys::{ },
    // Punctuation は `/=` の `/` なども置き換えるので、Ligature を先に適用する
    @symbols.Ligature::{ },
    @symbols.Punctuation::{ },
    @spacing.SpaceScripts::{ },
    @spacing.SpaceUnits::{ },
  ]
}
