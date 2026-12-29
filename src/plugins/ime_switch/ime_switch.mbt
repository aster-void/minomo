///|
/// 変換なし (直接入力) の間、キーをアプリに渡す。状態は全入力欄で共有する。
/// 切り替えは、`turn_on` などの動作を `KeyBindings` でキーに割り当てて行う。
/// 変換なしの間に、動作が `core` へキーを渡さないように、`KeyBindings` は `ImeSwitch` より外側に置く。
struct ImeSwitch {
  mut open : Bool
}

///|
pub fn ImeSwitch::new() -> ImeSwitch {
  { open: true, }
}

///|
pub impl @plugins.Plugin for ImeSwitch with fn on_key(self, event, next~) {
  if self.open {
    next(event)
  } else {
    next({ ..event, command: Exit, })
  }
}

///|
/// 変換ありにする。
pub fn ImeSwitch::turn_on(self : ImeSwitch) -> @key_bindings.Action {
  (event, next) => { ..self.switch(true, event, next), handled: true, }
}

///|
/// 変換なしにする。
pub fn ImeSwitch::turn_off(self : ImeSwitch) -> @key_bindings.Action {
  (event, next) => { ..self.switch(false, event, next), handled: true, }
}

///|
pub fn ImeSwitch::toggle(self : ImeSwitch) -> @key_bindings.Action {
  (event, next) => { ..self.switch(!self.open, event, next), handled: true, }
}

///|
/// 変換なしにして、キーをアプリに渡す。Esc を、vim などのノーマルモードに戻る操作とみなすときに使う。
pub fn ImeSwitch::leave(self : ImeSwitch) -> @key_bindings.Action {
  (event, next) => self.switch(false, event, next)
}

///|
/// 未確定文字列を確定してから切り替える。確定に失敗したら切り替えない。
fn ImeSwitch::switch(
  self : ImeSwitch,
  open : Bool,
  event : @plugins.KeyEvent,
  next : (@plugins.KeyEvent) -> @core.Step raise @engine.EngineError,
) -> @core.Step raise @engine.EngineError {
  let step = next({ ..event, command: Exit, })
  if step.state is Empty {
    self.open = open
  }
  step
}
