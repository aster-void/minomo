///|
/// 変換キーで変換あり、無変換キーで変換なし (直接入力) にする。状態は全入力欄で共有する。
/// Esc は IME の操作に使わず、確定してからアプリに渡し、変換なしにする (vim などのノーマルモードに戻る操作とみなす)。
struct ImeSwitch {
  mut open : Bool
}

///|
pub fn ImeSwitch::new() -> ImeSwitch {
  { open: true, }
}

///|
pub impl @plugins.Plugin for ImeSwitch with fn on_key(self, event, next~) {
  match event.keyval {
    // Muhenkan
    0xff22 => { ..self.switch(false, event, next), handled: true, }
    // Henkan
    0xff23 => { ..self.switch(true, event, next), handled: true, }
    _ if event.key is Escape => self.switch(false, event, next)
    _ => if self.open { next(event) } else { next({ ..event, key: Other, }) }
  }
}

///|
/// 未確定文字列を確定してから切り替える。確定に失敗したら切り替えない。
fn ImeSwitch::switch(
  self : ImeSwitch,
  open : Bool,
  event : @plugins.KeyEvent,
  next : (@plugins.KeyEvent) -> @core.Step raise @engine.EngineError,
) -> @core.Step raise @engine.EngineError {
  let step = next({ ..event, key: Other, })
  if step.state is Empty {
    self.open = open
  }
  step
}
