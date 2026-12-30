///|
/// 押されたキーに割り当てた動作を実行する。動作は、そのキーのときだけ `on_key` を呼ぶプラグイン
struct KeyBindings {
  bindings : Array[(Chord, &@plugins.Plugin)]
}

///|
/// キーの表記は `C-h`・`C-?`・`S-F7`・`Down` など。解釈できない表記か、キーの重複があれば abort する。
pub fn KeyBindings::new(
  bindings : Array[(String, &@plugins.Plugin)],
) -> KeyBindings {
  for i, binding in bindings {
    if bindings[:i].any(b => b.0 == binding.0) {
      abort("キーの割り当てが重複している: \{binding.0}")
    }
  }
  { bindings: bindings.map(b => (Chord::parse(b.0), b.1)), }
}

///|
pub impl @plugins.Plugin for KeyBindings with fn on_key(self, event, next~) {
  match self.bindings.iter().find_first(b => b.0.matches(event.press)) {
    Some((_, action)) => action.on_key(event, next~)
    None => next(event)
  }
}
