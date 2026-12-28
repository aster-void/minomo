///|
/// 押されたキー。`core` は `key` だけを見る。
pub(all) struct KeyEvent {
  /// X11 の keysym
  keyval : Int32
  /// IBus の修飾キーのビット
  modifiers : Int32
  key : @core.Key
}

///|
/// `core.handle` を包む層。修飾キー単独のキーとパスワード欄のキーは届かない。
pub(open) trait Middleware {
  /// `next` は内側の層を呼ぶ。状態を進めずに `Step` を返すだけなので、2 回呼ぶと前の `Step` の確定が失われる。
  fn on_key(Self, KeyEvent, next~ : (KeyEvent) -> @core.Step) -> @core.Step
}
