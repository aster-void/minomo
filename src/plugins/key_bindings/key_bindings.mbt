///|
/// キーに割り当てる動作。`Plugin::on_key` と同じ形で、2 つ目の引数が `next`。
pub type Action = (
  @plugins.KeyEvent,
  (@plugins.KeyEvent) -> @core.Step raise @engine.EngineError,
) -> @core.Step raise @engine.EngineError

///|
/// `core` に渡す命令を置き換えるだけの動作を作る。`command` が None を返したら、命令を変えずに渡す。
pub fn replace_command(
  command : (@plugins.KeyEvent) -> @core.Command? raise @engine.EngineError,
) -> Action {
  (event, next) => {
    match command(event) {
      Some(command) => next({ ..event, command, })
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
  match self.bindings.iter().find_first(b => b.0.matches(event.press)) {
    Some((_, action)) => action(event, next)
    None => next(event)
  }
}
