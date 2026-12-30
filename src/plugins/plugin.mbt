///|
/// キー処理と変換を包む層。既定の実装は何もしないので、必要なメソッドだけを実装する。
/// 配列の先頭のプラグインが最も外側になる。`next` は内側の層を呼ぶ。
pub(open) trait Plugin {
  /// `core.handle` を包む。修飾キー単独のキーとパスワード欄のキーは届かない。
  /// `next` は、状態を進めずに `Step` を返すだけなので、2 回呼ぶと前の `Step` の確定が失われる。
  /// 失敗したら、状態を変えずにエラーを表示する。
  fn on_key(
    Self,
    KeyEvent,
    next~ : (KeyEvent) -> @core.Step raise @engine.EngineError,
  ) -> @core.Step raise @engine.EngineError = _
  /// エンジンの変換を包む。`next` に渡す記号の列と、`next` が返した候補を加工する。
  /// `next` を呼ばずに返せば、打鍵を変換しない。打鍵のままの候補は `core` が後で加えるので、加工されない。
  fn on_convert(Self, Request, next~ : Convert) -> Response raise @engine.EngineError = _
}

///|
impl Plugin with fn on_key(_, event, next~) {
  next(event)
}

///|
impl Plugin with fn on_convert(_, request, next~) {
  next(request)
}

///|
/// 押されたキーと、入力欄の状態。`core` は `command` だけを見る。
pub(all) struct KeyEvent {
  press : @key.Press
  /// キーの動作。プラグインが置き換える
  command : @core.Command
  /// カーソルの左の文章
  left : String
  /// カーソルの右の文章。アプリが知らせなければ空
  right : String
  /// 未確定文字列の打鍵。未確定文字列が無ければ None
  raw : String?
  /// 入力中なら、ライブ変換の結果を返す。表示が打鍵に追いついていなければ、エンジンを呼ぶので、使うときだけ呼び出す。
  live : (() -> String raise @engine.EngineError)?
  /// 選べる候補も予測も無ければ None
  selection : Selection?
  /// 打鍵を、日本語はかな、英単語は英字のままにして読む。エンジンを呼ぶので、使うときだけ呼び出す。
  reading : (String) -> String raise @engine.EngineError
}

///|
/// 候補か、入力中の予測の選択
pub(all) struct Selection {
  /// 予測を選ぶ前は None
  index : Int32?
  /// 候補の数
  count : Int32
}
