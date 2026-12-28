///|
/// キーに割り当てる動作。`Plugin::on_key` と同じ形で、2 つ目の引数が `next`。
pub type Action = (
  @plugins.KeyEvent,
  (@plugins.KeyEvent) -> @core.Step raise @engine.EngineError,
) -> @core.Step raise @engine.EngineError

///|
/// `core` に渡すキーを置き換えるだけの動作を作る。`key` が None を返したら、キーを変えずに渡す。
pub fn replace_key(
  key : (@plugins.KeyEvent) -> @core.Key? raise @engine.EngineError,
) -> Action {
  (event, next) => {
    match key(event) {
      Some(key) => next({ ..event, key, })
      None => next(event)
    }
  }
}

///|
/// 押されたキーに割り当てた動作を実行する。
struct KeyBindings {
  bindings : Array[(Chord, Action)]
}

///|
/// キーの表記は `C-h`・`C-?`・`S-F7`・`Down` など。解釈できない表記か、キーの重複があれば abort する。
pub fn KeyBindings::new(bindings : Array[(String, Action)]) -> KeyBindings {
  for i, binding in bindings {
    if bindings[:i].any(b => b.0 == binding.0) {
      abort("キーの割り当てが重複している: \{binding.0}")
    }
  }
  { bindings: bindings.map(b => (Chord::parse(b.0), b.1)), }
}

///|
pub impl @plugins.Plugin for KeyBindings with fn on_key(self, event, next~) {
  match self.bindings.iter().find_first(b => b.0.matches(event)) {
    Some((_, action)) => action(event, next)
    None => next(event)
  }
}
