///|
/// 変換キーで変換あり、無変換キーで変換なし (直接入力) にする。状態は全入力欄で共有する。
struct ImeSwitch {
  mut open : Bool
}

///|
pub fn ImeSwitch::new() -> ImeSwitch {
  { open: true, }
}

///|
pub impl @middleware.Middleware for ImeSwitch with fn on_key(self, event, next~) {
  match event.keyval {
    // Muhenkan
    0xff22 => self.switch(false, event, next)
    // Henkan
    0xff23 => self.switch(true, event, next)
    _ => if self.open { next(event) } else { next({ ..event, key: Other, }) }
  }
}

///|
/// 未確定文字列を確定してから切り替える。確定に失敗したら切り替えない。
fn ImeSwitch::switch(
  self : ImeSwitch,
  open : Bool,
  event : @middleware.KeyEvent,
  next : (@middleware.KeyEvent) -> @core.Step,
) -> @core.Step {
  let step = next({ ..event, key: Other, })
  if step.state is Empty {
    self.open = open
  }
  { ..step, handled: true, }
}
