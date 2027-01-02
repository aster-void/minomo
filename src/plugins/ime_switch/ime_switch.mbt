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
pub impl @plugins.KeyMiddleware for ImeSwitch with fn on_key(self, event, next~) {
  if self.open {
    next(event)
  } else {
    next({ ..event, command: Exit, })
  }
}

///|
/// 変換ありにする。
pub fn ImeSwitch::turn_on(self : ImeSwitch) -> &@plugins.KeyMiddleware {
  Switch::{ ime: self, to: _ => true, passes_key: false, }
}

///|
/// 変換なしにする。
pub fn ImeSwitch::turn_off(self : ImeSwitch) -> &@plugins.KeyMiddleware {
  Switch::{ ime: self, to: _ => false, passes_key: false, }
}

///|
pub fn ImeSwitch::toggle(self : ImeSwitch) -> &@plugins.KeyMiddleware {
  Switch::{ ime: self, to: open => !open, passes_key: false, }
}

///|
/// 変換なしにして、キーをアプリに渡す。Esc を、vim などのノーマルモードに戻る操作とみなすときに使う。
pub fn ImeSwitch::leave(self : ImeSwitch) -> &@plugins.KeyMiddleware {
  Switch::{ ime: self, to: _ => false, passes_key: true, }
}

///|
/// 未確定文字列を確定してから切り替える動作。確定に失敗したら切り替えない。
priv struct Switch {
  ime : ImeSwitch
  to : (Bool) -> Bool
  passes_key : Bool
}

///|
impl @plugins.KeyMiddleware for Switch with fn on_key(self, event, next~) {
  let step = next({ ..event, command: Exit, })
  if step.state is Empty {
    self.ime.open = (self.to)(self.ime.open)
  }
  if self.passes_key {
    step
  } else {
    { ..step, handled: true, }
  }
}
