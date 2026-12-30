///|
/// 次の通知が届くまで待つ。形式は `read_incoming`
extern "C" fn receive_ffi() -> String = "minomo_jni_receive"

///|
/// 形式は `write_effects`
#borrow(id, effects)
extern "C" fn send_ffi(id : String, effects : String) -> Unit = "minomo_jni_send"

///|
extern "C" fn has_pending_ffi() -> Bool = "minomo_jni_has_pending"

///|
/// `android/` の `Engine.kt` と通信する。`@connection.run` を呼んだスレッドが、Java のメソッドを呼ぶ。
pub(all) struct Jni {}

///|
pub impl @connection.Connection for Jni with fn receive(_) {
  let text = receive_ffi()
  // 理由には打鍵が入るので、エラーに含めない
  let json = @json.parse(text) catch {
    _ => raise ConnectionError("JSON でない通知")
  }
  read_incoming(json)
}

///|
pub impl @connection.Connection for Jni with fn send(_, id, effects) {
  if effects != [] {
    send_ffi(id, write_effects(effects).stringify())
  }
}

///|
pub impl @connection.Connection for Jni with fn has_pending(_) {
  has_pending_ffi()
}

///|
/// 入力欄は最初の通知で作られるので、`Opened` は届かない。
fn read_incoming(
  json : Json,
) -> @connection.Incoming raise @connection.ConnectionError {
  match json {
    { "id": String(id), "key": String(key), .. } =>
      Event(id, Key({ key: read_key(key), modifiers: @key.no_modifiers, }))
    { "id": String(id), "left": String(left), "right": String(right), .. } =>
      Event(id, Surrounding(left~, right~))
    { "id": String(id), "secret": True, .. } => Event(id, Secret(true))
    { "id": String(id), "accept": String(text), .. } =>
      Event(id, Command(Accept(text)))
    { "id": String(id), "convert": True, .. } => Event(id, Command(Convert))
    { "id": String(id), "cancel": True, .. } => Event(id, Command(Cancel))
    { "id": String(id), "closed": True, .. } => Closed(id)
    _ => raise ConnectionError("未知の形式の通知")
  }
}

///|
/// 文字以外のキーは、対応する制御文字で届く。
fn read_key(key : String) -> @key.Key raise @connection.ConnectionError {
  match key {
    " " => Space
    "\n" => Enter
    "\b" => Backspace
    // 左と右の矢印キー
    "\u{1c}" | "\u{1d}" => Unknown
    "\u{1e}" => KanaModifier
    "\u{1f}" => KanaSemivoiced
    [c] => Char(c)
    _ => raise ConnectionError("1 文字でないキー")
  }
}

///|
fn write_effects(effects : Array[@session.Effect]) -> Json {
  Json::array(
    effects.map(effect => {
      match effect {
        Commit(text) => { "commit": Json::string(text) }
        Preedit(None) => { "preedit": Json::null() }
        Preedit(Some({ text, converted, })) =>
          {
            "preedit": Json::string(text),
            "converted": Json::boolean(converted),
          }
        Candidates(None) => { "candidates": Json::null() }
        Candidates(Some({ candidates: { first, rest, }, index, })) =>
          {
            "candidates": Json::array(
              [first, ..rest].map(candidate => {
                let { text, description, } = candidate
                {
                  "text": Json::string(text),
                  "description": description.map_or(Json::null(), Json::string),
                }
              }),
            ),
            "index": index.map_or(Json::null(), index => {
              Json::number(index.to_double())
            }),
          }
        Message(message) =>
          { "message": message.map_or(Json::null(), Json::string) }
        PassKey => { "passKey": Json::boolean(true) }
      }
    }),
  )
}
