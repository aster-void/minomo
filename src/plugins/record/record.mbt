///|
/// 打ち間違いを直したか、変換結果を直したとみられる入力の打鍵を、1 件 1 行の JSON でファイルに追記する。
/// 次のどれかに当てはまる入力を、確定したときに記録する。
/// - 打鍵を削除した
/// - 1 番目以外の候補か、置き換えた文字列 (F7 など) を確定した
/// - 変換してから確定するまでに `HESITATION_MS` 以上かかった
///
/// フォーカスの移動による確定は `on_key` に届かないので、記録しない。
struct Record {
  append : (String) -> Bool
  /// ミリ秒
  now : () -> UInt64
  mut input : Input?
}

///|
/// 未確定の入力 1 つの経過
priv struct Input {
  started : UInt64
  keys : Array[Json]
  mut left : String
  mut deleted : Bool
  mut converted : UInt64?
  mut shown : Shown
}

///|
priv enum Shown {
  Live
  Candidates(@engine.Candidates, Int32)
  Replaced
}

///|
const HESITATION_MS : UInt64 = 3000

///|
/// `path` のファイルに追記する。
pub fn Record::new(path : String) -> Record {
  { append: line => append_file(path, line), now: @env.now, input: None, }
}

///|
pub impl @plugins.Plugin for Record with fn on_key(self, event, next~) {
  let now = (self.now)()
  let input = match self.input {
    Some(input) if event.raw is Some(_) => input
    _ => Input::new(now)
  }
  let step = next(event)
  let raw = step.state.raw()
  input.press(event, now)
  match step.commit {
    Some(text) => {
      // 確定と同時に始まった次の入力 (変換中に打った文字)
      self.input = if raw is Some(_) {
        let input = Input::new(now)
        input.press(event, now)
        Some(input)
      } else {
        None
      }
      if input.is_corrected(now) &&
        !(self.append)(input.to_line(event.raw.unwrap_or(""), text)) {
        // 記録に失敗しても、確定は取り消さない
        return {
          ..step,
          error: Some(EngineError("打鍵を記録できない")),
        }
      }
    }
    None => {
      input.deleted = input.deleted ||
        (
          event.raw is Some(before) &&
          raw.unwrap_or("").length() < before.length()
        )
      input.show(step.state, now)
      self.input = if raw is Some(_) { Some(input) } else { None }
    }
  }
  step
}

///|
fn Input::new(now : UInt64) -> Input {
  {
    started: now,
    keys: [],
    left: "",
    deleted: false,
    converted: None,
    shown: Live,
  }
}

///|
fn Input::press(self : Input, event : @plugins.KeyEvent, now : UInt64) -> Unit {
  self.keys.push(
    Json::array([
      Json::number(event.keyval.to_double()),
      Json::number(event.modifiers.to_double()),
      Json::number((now - self.started).to_double()),
    ]),
  )
}

///|
fn Input::show(self : Input, state : @core.State, now : UInt64) -> Unit {
  match state {
    Converted(source, candidates, index~) => {
      self.left = source.left
      self.shown = Candidates(candidates, index)
      if self.converted is None {
        self.converted = Some(now)
      }
    }
    Replaced(source, _) => {
      self.left = source.left
      self.shown = Replaced
    }
    Composing(live~, ..) => {
      if live is Some(live) {
        self.left = live.source.left
      }
      self.shown = Live
    }
    Empty => ()
  }
}

///|
fn Input::is_corrected(self : Input, now : UInt64) -> Bool {
  self.deleted ||
  self.shown is (Replaced | Candidates(_, 1..<_)) ||
  (self.converted is Some(at) && now - at >= HESITATION_MS)
}

///|
/// `keys` は [keysym, 修飾キー, 最初の打鍵からのミリ秒] の配列。`typed` は、削除した打鍵を含まない。
fn Input::to_line(self : Input, typed : String, committed : String) -> String {
  let line : Map[String, Json] = {
    "at": Json::number(self.started.to_double()),
    "left": Json::string(self.left),
    "keys": Json::array(self.keys),
    "typed": Json::string(typed),
    "committed": Json::string(committed),
  }
  if self.shown is Candidates({ first, rest, }, index) {
    line["candidates"] = Json::array(
      [first, ..rest].map(c => Json::string(c.text)),
    )
    line["selected"] = Json::number(index.to_double())
  }
  "\{Json::object(line).stringify()}\n"
}

///|
#borrow(path, bytes)
extern "C" fn append_file_ffi(
  path : Bytes,
  bytes : Bytes,
  size : Int32,
) -> Bool = "minomo_append_file"

///|
fn append_file(path : String, text : String) -> Bool {
  let bytes = @utf8.encode(text)
  append_file_ffi(@utf8.encode("\{path}\u{0}"), bytes, bytes.length())
}
