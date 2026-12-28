///|
/// キーに割り当てる動作。`core` に渡すキーを返す。None なら、割り当てが無いときと同じ扱いになる。
pub type Action = (@plugins.KeyEvent) -> @core.Key? raise @engine.EngineError

///|
/// 押されたキーを、割り当てた動作に置き換える。
struct KeyBindings {
  bindings : Array[(Chord, Action)]
}

///|
/// キーの表記は `C-h`・`S-F7`・`Down` など。解釈できない表記があれば abort する。
pub fn KeyBindings::new(bindings : Array[(String, Action)]) -> KeyBindings {
  { bindings: bindings.map(b => (Chord::parse(b.0), b.1)), }
}

///|
pub impl @plugins.Plugin for KeyBindings with fn on_key(self, event, next~) {
  for binding in self.bindings {
    let (chord, action) = binding
    if chord.matches(event) && action(event) is Some(key) {
      return next({ ..event, key, })
    }
  }
  next(event)
}
