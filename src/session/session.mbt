///|
/// 入力欄に起きたこと
#derive(Eq, Debug)
pub(all) enum Event {
  Key(@key.Press)
  /// カーソルの左右の文章が変わった
  Surrounding(left~ : String, right~ : String)
  /// アプリが `Surrounding` を送れるか。送れるアプリに移っても、文章が最後の `Surrounding` と同じなら、`Surrounding` は届かない
  SupportsSurrounding(Bool)
  /// パスワード欄か。パスワード欄では、すべてのキーをアプリに渡す
  Secret(Bool)
  /// 候補の一覧をクリックしたときのような、キーによらない操作
  Command(@core.Command)
  /// フォーカスが外れた。未確定文字列の確定は、`Connection` かアプリが行う
  Reset
}

///|
#derive(Eq, Debug)
pub(all) struct Preedit {
  text : String
  /// 変換キーを押した後か
  converted : Bool
}

///|
#derive(Eq, Debug)
pub(all) struct Selected {
  candidates : @engine.Candidates
  /// 入力中の予測では None
  index : Int32?
}

///|
/// 入力欄への指示。配列の先頭から順に行う。表示の指示は、変わったときだけ出す。
#derive(Eq, Debug)
pub(all) enum Effect {
  Commit(String)
  /// 未確定文字列の表示。None なら消す
  Preedit(Preedit?)
  /// 選べる候補か、入力中の予測。無ければ None。`always_lists` でなければ、変換した候補が 1 つだけのときと、入力中で予測が無いときも None
  Candidates(Selected?)
  /// 利用者に伝えるエラー。None なら消す
  Message(String?)
  /// `Key` で受け取ったキーをアプリに渡す。無ければ、Minomo が処理したのでアプリに渡さない
  PassKey
}

///|
/// 入力欄 1 つの状態。OS との入出力をしないので、受信を待つ環境 (`@connection.run`) からも、
/// OS がコールバックで呼ぶ環境からも使える。
struct Session {
  engine : &@engine.Engine
  plugins : Array[&@plugins.Plugin]
  /// 入力中に、ほかのエラーが無ければ表示する
  notice : String?
  /// 変換キーを押す前から候補を出すか。タッチで候補を選ぶ環境のためのもの
  always_lists : Bool
  mut state : @core.State
  /// カーソルの左の文章。アプリが知らせるまでは、続けて確定した文字列で補う
  mut left : String
  /// カーソルの右の文章。アプリが知らせなければ空
  mut right : String
  /// 最後に届いた `Surrounding`
  mut reported : (String, String)?
  /// `reported` が、今のアプリの文章か
  mut surrounding : Bool
  mut secret : Bool
  mut preedit : Preedit?
  mut selected : Selected?
  mut message : String?
}

///|
/// `engine` は、`plugins` を適用済みのもの。
pub fn Session::new(
  engine : &@engine.Engine,
  plugins : Array[&@plugins.Plugin],
  notice? : String,
  always_lists~ : Bool = false,
) -> Session {
  {
    engine,
    plugins,
    notice,
    always_lists,
    state: Empty,
    left: "",
    right: "",
    reported: None,
    surrounding: false,
    secret: false,
    preedit: None,
    selected: None,
    message: None,
  }
}

///|
pub fn Session::handle(self : Session, event : Event) -> Array[Effect] {
  match event {
    Key(_) if self.secret => [PassKey]
    Key(press) => self.press(press)
    Surrounding(left~, right~) => {
      self.reported = Some((left, right))
      self.surrounding = true
      self.restore_surrounding()
      []
    }
    SupportsSurrounding(supports) => {
      self.surrounding = supports && self.reported is Some(_)
      self.restore_surrounding()
      []
    }
    Secret(secret) => {
      self.secret = secret
      []
    }
    Command(command) =>
      self.apply(@core.handle(self.state, self.engine, self.left, command))
    Reset => {
      // 未確定文字列の表示は、確定した側が消す
      self.preedit = None
      self.restore_surrounding()
      self.update(Empty, None)
    }
  }
}

///|
/// 左右の文章を、アプリが最後に知らせた文章に戻す。
fn Session::restore_surrounding(self : Session) -> Unit {
  let (left, right) = match self.reported {
    Some(texts) if self.surrounding => texts
    _ => ("", "")
  }
  self.left = left
  self.right = right
}

///|
/// 未処理の `Event` が無いときに呼ぶ。ライブ変換を行う。
pub fn Session::idle(self : Session) -> Array[Effect] {
  try @core.idle(self.state, self.engine, self.left) catch {
    error => self.update(self.state, Some(error))
  } noraise {
    state => self.update(state, None)
  }
}

///|
/// プラグインが置き換える前の、キーの動作
fn command(press : @key.Press) -> @core.Command {
  if press.modifiers.control || press.modifiers.other {
    return Exit
  }
  match press.key {
    Char(c) => Insert(c)
    Space => Convert
    Enter => Commit
    Backspace => DeleteBack
    Escape => Cancel
    Up
    | Down
    | Tab
    | F(_)
    | Henkan
    | Muhenkan
    | ZenkakuHankaku
    | KanaModifier
    | KanaSemivoiced
    | Unknown => Exit
  }
}

///|
fn Session::press(self : Session, press : @key.Press) -> Array[Effect] {
  let core : (@plugins.KeyEvent) -> @core.Step raise @engine.EngineError = event => {
    @core.handle(self.state, self.engine, self.left, event.command)
  }
  // 先頭の要素を最も外側にする
  let handler = self.plugins.rev_fold(init=core, (next, plugin) => {
    event => plugin.on_key(event, next~)
  })
  let step = handler({
    press,
    command: command(press),
    left: self.left,
    right: self.right,
    raw: self.state.raw(),
    live: @core.live(self.state, self.engine, self.left),
    selection: selected(self.state).map(s => {
      index: s.index,
      count: s.candidates.length(),
    }),
    reading: symbols => self.engine.reading({ left: self.left, symbols, }),
  }) catch {
    error =>
      { state: self.state, handled: true, commit: None, error: Some(error), }
  }
  let effects = self.apply(step)
  if !step.handled {
    effects.push(PassKey)
    if !self.surrounding {
      // 文字を挿入・削除するキーなら、左文脈も同じように変える。それ以外は、アプリが改行やカーソルの移動をしたかもしれない
      match press {
        { key: Char(c), modifiers: { control: false, other: false, .. }, } =>
          self.left += c.to_string()
        { key: Space, modifiers: { control: false, other: false, .. }, } =>
          self.left += " "
        { key: Backspace, modifiers: { control: false, other: false, .. }, } => {
          let chars = self.left.to_array()
          ignore(chars.pop())
          self.left = String::from_array(chars)
        }
        _ => self.left = ""
      }
    }
  }
  effects
}

///|
/// 確定し、状態を更新する。
fn Session::apply(self : Session, step : @core.Step) -> Array[Effect] {
  let effects : Array[Effect] = []
  if step.commit is Some(text) {
    effects.push(Commit(text))
    self.left += text
  }
  effects.append(self.update(step.state, step.error))
  effects
}

///|
/// 状態を更新し、表示の差を返す。
fn Session::update(
  self : Session,
  state : @core.State,
  error : @engine.EngineError?,
) -> Array[Effect] {
  self.state = state
  let preedit : Preedit? = match @core.view(state) {
    Hidden => None
    Composing(text, ..) => Some({ text, converted: false, })
    Converted(candidates, index~) =>
      Some({ text: candidates.at(index).text, converted: true, })
  }
  let selected = match @core.view(state) {
    Composing(_, candidates~, suggestions=[]) if self.always_lists =>
      match candidates {
        Some(candidates) => Some({ candidates, index: None, })
        // 打鍵のたびに一覧が消えないように、変換が追いつくまで前の候補を残す
        None if error is None => self.selected
        None => None
      }
    Converted(candidates, index~) if self.always_lists =>
      Some({ candidates, index: Some(index), })
    _ => selected(state)
  }
  let message = match error {
    Some(EngineError(reason)) => Some(reason)
    None if preedit is Some(_) => self.notice
    None => None
  }
  let effects : Array[Effect] = []
  if self.selected != selected {
    self.selected = selected
    effects.push(Candidates(selected))
  }
  if self.preedit != preedit {
    self.preedit = preedit
    effects.push(Preedit(preedit))
  }
  if self.message != message {
    self.message = message
    effects.push(Message(message))
  }
  effects
}

///|
fn selected(state : @core.State) -> Selected? {
  match @core.view(state) {
    Converted(candidates, index~) if candidates.length() > 1 =>
      Some({ candidates, index: Some(index), })
    Composing(_, suggestions=[first, .. rest], ..) =>
      Some({ candidates: { first, rest: rest.to_owned(), }, index: None, })
    _ => None
  }
}
