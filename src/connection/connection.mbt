///|
#derive(Debug)
pub(all) suberror ConnectionError {
  ConnectionError(String)
}

///|
/// 接続の中で入力欄を区別する文字列
pub type ContextId = String

///|
#derive(Eq, Debug)
pub(all) enum Incoming {
  Opened(ContextId)
  Closed(ContextId)
  Event(ContextId, @session.Event)
  /// 接続が切れた。以後は受信しない
  Disconnected
}

///|
/// 入力欄との通信。バスの名前・メッセージの形式・表示できるもの (候補の一覧など) の違いは、実装が吸収する。
pub(open) trait Connection {
  /// 次の通知が届くまで待つ。
  fn receive(Self) -> Incoming raise ConnectionError
  /// `Event` を受け取るたびに 1 回、必ず呼ばれる。指示が無ければ空の配列を渡す。`Event` を受け取っていないときにも呼ばれる。
  fn send(Self, ContextId, Array[@session.Effect]) -> Unit raise ConnectionError
  /// `receive` が待たずに返るか
  fn has_pending(Self) -> Bool
}

///|
/// 接続が切れるまで、通知を処理する。`open` は、入力欄ごとの `Session` を作る。
pub fn run(
  connection : &Connection,
  open~ : () -> @session.Session,
) -> Unit raise ConnectionError {
  let sessions : Map[ContextId, @session.Session] = Map([])
  // ライブ変換が必要かもしれない入力欄
  let mut dirty : ContextId? = None
  for ;; {
    // 推論が打鍵に追いつかない間は、途中の入力のライブ変換を省く
    if dirty is Some(id) && !connection.has_pending() {
      dirty = None
      if sessions.get(id) is Some(session) {
        connection.send(id, session.idle())
      }
      continue
    }
    match connection.receive() {
      Opened(id) => sessions[id] = open()
      Closed(id) => sessions.remove(id)
      Event(id, event) => {
        let session = sessions.get_or_init(id, open)
        connection.send(id, session.handle(event))
        if event is (Key(_) | Command(_) | Surrounding(..)) {
          dirty = Some(id)
        }
      }
      Disconnected => return
    }
  }
}
