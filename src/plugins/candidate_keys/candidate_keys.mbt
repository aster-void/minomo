///|
/// 変換中に、修飾キーなしの ↓ と ↑ で次と前の候補を選ぶ。
pub(all) struct CandidateKeys {}

///|
pub impl @plugins.Plugin for CandidateKeys with fn on_key(_, event, next~) {
  guard event.selection is Some({ index, count, }) &&
    (event.modifiers & (@plugins.SHIFT_MASK | @plugins.SHORTCUT_MASK)) == 0 else {
    return next(event)
  }
  match event.keyval {
    // Down, KP_Down
    0xff54 | 0xff99 => next({ ..event, key: Select((index + 1) % count), })
    // Up, KP_Up
    0xff52 | 0xff97 =>
      next({ ..event, key: Select((index + count - 1) % count), })
    _ => next(event)
  }
}
