///|
/// 既定の実装は何もしないので、必要なメソッドだけを実装する。
pub(open) trait Plugin {
  /// 打鍵を、エンジンに渡す記号列に加工する。配列の先頭のプラグインから適用する。
  fn preprocess(Self, symbols : String) -> String = _
  /// 打鍵を加工も変換もせずに表示・確定するか。どれか 1 つのプラグインが true を返せばよい。
  fn is_literal(Self, symbols : String) -> Bool = _
  /// `core.handle` を包む。配列の先頭のプラグインが最も外側になる。修飾キー単独のキーとパスワード欄のキーは届かない。
  /// `next` は内側の層を呼ぶ。状態を進めずに `Step` を返すだけなので、2 回呼ぶと前の `Step` の確定が失われる。
  /// 失敗したら、状態を変えずにエラーを表示する。
  fn on_key(
    Self,
    KeyEvent,
    next~ : (KeyEvent) -> @core.Step raise @engine.EngineError,
  ) -> @core.Step raise @engine.EngineError = _
  /// 変換結果を、表示・確定する文字列に加工する。配列の先頭のプラグインから適用する。打鍵のままの候補には適用しない。
  fn postprocess(Self, left~ : String, text : String) -> String = _
  /// エンジンの候補の後ろに加える候補。`raw` は打鍵のまま、`symbols` は `preprocess` で加工した記号列。
  /// エンジンの候補と同じ文字列なら、加える代わりに、その候補の説明にする。`postprocess` は適用しない。
  fn candidates(Self, raw~ : String, symbols~ : String) -> Array[
    @engine.Candidate,
  ] = _
}

///|
impl Plugin with fn preprocess(_, symbols) {
  symbols
}

///|
impl Plugin with fn is_literal(_, symbols) {
  ignore(symbols)
  false
}

///|
impl Plugin with fn on_key(_, event, next~) {
  next(event)
}

///|
impl Plugin with fn postprocess(_, left~, text) {
  ignore(left)
  text
}

///|
impl Plugin with fn candidates(_, raw~, symbols~) {
  ignore(raw)
  ignore(symbols)
  []
}

///|
/// IBus の Shift
pub const SHIFT_MASK : Int32 = 1

///|
/// IBus の Control
pub const CONTROL_MASK : Int32 = 1 << 2

///|
/// IBus の Control, Mod1 (Alt), Mod4, Super, Hyper, Meta
pub const SHORTCUT_MASK : Int32 = (1 << 2) |
  (1 << 3) |
  (1 << 6) |
  (1 << 26) |
  (1 << 27) |
  (1 << 28)

///|
/// 押されたキー。`core` は `key` だけを見る。
pub(all) struct KeyEvent {
  /// X11 の keysym
  keyval : Int32
  /// IBus の修飾キーのビット
  modifiers : Int32
  key : @core.Key
  /// 未確定文字列の打鍵。未確定文字列が無ければ None
  raw : String?
  /// 選べる候補が 2 つ以上なければ None
  selection : Selection?
  /// 打鍵を、日本語はかな、英単語は英字のままにして読む。エンジンを呼ぶので、使うときだけ呼び出す。
  reading : (String) -> String raise @engine.EngineError
}

///|
/// 変換中の候補の選択
pub(all) struct Selection {
  index : Int32
  /// 候補の数
  count : Int32
}
