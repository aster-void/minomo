///|
/// キー処理を包む層。キーのミドルウェアの配列の先頭が最も外側になる。`next` は内側の層を呼ぶ。
pub(open) trait KeyMiddleware {
  /// `core.handle` を包む。修飾キー単独のキーとパスワード欄のキーは届かない。
  /// `next` は、状態を進めずに `Step` を返すだけなので、2 回呼ぶと前の `Step` の確定が失われる。
  /// 失敗したら、状態を変えずにエラーを表示する。
  fn on_key(
    Self,
    KeyEvent,
    next~ : (KeyEvent) -> @core.Step raise @engine.EngineError,
  ) -> @core.Step raise @engine.EngineError
}

///|
/// エンジンの変換を包む層。変換のミドルウェアの配列の先頭が最も外側になる。`next` は内側の層を呼ぶ。
pub(open) trait ConvertMiddleware {
  /// エンジンの変換を包む。`next` に渡す記号の列と、`next` が返した候補を加工する。
  /// `next` を呼ばずに返せば、打鍵を変換しない。打鍵のままの候補は `core` が後で加えるので、加工されない。
  fn on_convert(Self, Request, next~ : Convert) -> Response raise @engine.EngineError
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
  /// 打鍵のライブ変換の結果を返す。表示が打鍵に追いついていなければ、エンジンを呼ぶので、使うときだけ呼び出す。未確定文字列が無ければ None
  live : (() -> @engine.Live raise @engine.EngineError)?
}
