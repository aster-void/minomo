///|
/// 押されたキーに割り当てた動作を実行する。動作は、そのキーのときだけ `on_key` を呼ぶプラグイン
struct KeyBindings {
  bindings : Array[(@key.Press, &@plugins.KeyMiddleware)]
}

///|
/// キーの重複があれば abort する。
pub fn KeyBindings::new(
  bindings : Array[(@key.Press, &@plugins.KeyMiddleware)],
) -> KeyBindings {
  let bindings = bindings.map(b => (normalize(b.0), b.1))
  for i, binding in bindings {
    if bindings[:i].any(b => b.0 == binding.0) {
      abort("キーの割り当てが重複している: \{binding.0.name()}")
    }
  }
  { bindings, }
}

///|
/// Caps Lock による大文字と、記号の Shift (要るかどうかは配列によって違う) を区別しない。
fn normalize(press : @key.Press) -> @key.Press {
  match press.key {
    Char(c) => {
      let shift = press.modifiers.shift && c.is_ascii_alphabetic()
      {
        key: Char(c.to_ascii_lowercase()),
        modifiers: { ..press.modifiers, shift, },
      }
    }
    _ => press
  }
}

///|
pub impl @plugins.KeyMiddleware for KeyBindings with fn on_key(
  self,
  event,
  next~,
) {
  let press = normalize(event.press)
  match self.bindings.iter().find_first(b => b.0 == press) {
    Some((_, action)) => action.on_key(event, next~)
    None => next(event)
  }
}
