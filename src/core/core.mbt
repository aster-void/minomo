///|
/// 変換元。`raw` は打鍵そのままで、エンジンには `input` を渡す。
#derive(Eq, Debug)
pub(all) struct Source {
  left : String
  raw : String
}

///|
fn Source::input(self : Source) -> @engine.Input {
  { left: self.left, symbols: self.raw, }
}

///|
/// ライブ変換の結果と、その変換元。
#derive(Eq, Debug)
pub(all) struct Live {
  source : Source
  result : @engine.Live
}

///|
#derive(Eq, Debug)
pub(all) enum State {
  Empty
  Composing(raw~ : String, live~ : Live?)
  Converted(Source, @engine.Candidates, index~ : Int32)
  /// 変換結果の代わりに、`Replace` で受け取った文字列を表示している。
  Replaced(Source, String)
}

///|
/// 未確定文字列の打鍵。未確定文字列が無ければ None
pub fn State::raw(self : State) -> String? {
  match self {
    Empty => None
    Composing(raw~, ..) => Some(raw)
    Converted(source, _, ..) | Replaced(source, _) => Some(source.raw)
  }
}

///|
/// 未確定文字列への命令。キーとの対応は、`session` とプラグインが決める。
#derive(Eq, Debug)
pub(all) enum Command {
  Insert(Char)
  /// 入力中の打鍵の最後の 1 文字を置き換える。入力中でなければ何もしない。
  ReplaceLast(Char)
  /// 次の候補を選ぶ。入力中なら、`open_candidates` の一覧から選んで変換中に進む。
  Next
  /// 前の候補を選ぶ。`Next` と同じ
  Previous
  /// 表示している候補を選んだまま、`open_candidates` の一覧を出して変換中に進む。
  Expand
  Commit
  /// 入力中なら打鍵を削除し、変換中なら入力中に戻る。
  DeleteBack
  /// 入力中なら打鍵を破棄し、変換中なら入力中に戻る。
  Cancel
  /// 未確定文字列の表示を置き換える。続く `Commit` などで、この文字列を確定する。
  Replace(String)
  /// 指定した番号の候補を選ぶ。入力中なら、`open_candidates` の一覧から選んで変換中に進む。表示が打鍵に追いついていないか、範囲外の番号なら、何もしない。
  Select(Int32)
  /// 表示している候補を確定する。表示が打鍵に追いついていないか、候補に無い文字列なら、何もしない。
  Accept(String)
  /// 確定して、押されたキーをアプリに渡す。
  Exit
}

///|
/// `handled` が false なら、押されたキーは、`commit` を確定した後にアプリへ渡す。
/// `error` があれば、`state` は変わらず、`commit` は None。
#derive(Eq, Debug)
pub(all) struct Step {
  state : State
  handled : Bool
  commit : String?
  error : @engine.EngineError?
}

///|
/// UI が描画する内容
#derive(Eq, Debug)
pub(all) enum View {
  Hidden
  /// `candidates` は、表示が打鍵に追いついていなければ None
  Composing(String, candidates~ : @engine.Candidates?)
  Converted(@engine.Candidates, index~ : Int32)
}

///|
fn Step::keep(state : State, handled~ : Bool) -> Step {
  { state, handled, commit: None, error: None, }
}

///|
fn Step::committed(text : String, next : State, handled~ : Bool) -> Step {
  { state: next, handled, commit: Some(text), error: None, }
}

///|
fn Step::failed(state : State, error : @engine.EngineError) -> Step {
  { state, handled: true, commit: None, error: Some(error), }
}

///|
fn compose(raw : String, live : Live?) -> State {
  if raw == "" {
    Empty
  } else {
    Composing(raw~, live~)
  }
}

///|
/// 現在の入力に対するライブ変換を返す。保持している結果が古ければ変換し直す。
fn fresh_live(
  engine : &@engine.Engine,
  source : Source,
  live : Live?,
) -> Live raise @engine.EngineError {
  match live {
    Some(l) if l.source == source => l
    _ => { source, result: engine.live(source.input()), }
  }
}

///|
/// 打鍵を、かな 1 つか英字 1 文字だけ削除する。区切りはライブ変換の解釈に合わせる。
/// 続けて削除する間は、最初の Backspace のときの解釈を使い、変換し直さない。
fn delete_last(
  engine : &@engine.Engine,
  left : String,
  raw : String,
  live : Live?,
) -> State {
  let live = match live {
    Some(l) if l.source.left == left && l.source.raw.has_prefix(raw) => live
    // 変換できなくても、削除はできるようにする
    _ => Some(fresh_live(engine, { left, raw, }, live)) catch { _ => live }
  }
  let chars = raw.to_array()
  let mut end = chars.length() - 1
  if live is Some(l) && l.source.raw.has_prefix(raw) {
    end = l.result.ends.iter().filter(e => e <= end).last().unwrap_or(0)
  }
  compose(String::from_array(chars[:end]), live)
}

///|
/// 確定する。確定する文字列を決められなければ、`state` のまま失敗する。
fn commit(
  state : State,
  engine : &@engine.Engine,
  left : String,
  next~ : State,
  handled~ : Bool,
) -> Step {
  let text = match state {
    Empty => return Step::keep(next, handled~)
    Composing(raw~, live~) =>
      try fresh_live(engine, { left, raw, }, live) catch {
        error => return Step::failed(state, error)
      } noraise {
        live => live.result.text
      }
    Converted(_, candidates, index~) => candidates.at(index).text
    Replaced(_, text) => text
  }
  Step::committed(text, next, handled~)
}

///|
/// 打鍵のままの候補を最後に加える。
fn with_raw(
  candidates : @engine.Candidates,
  raw : String,
) -> @engine.Candidates {
  if candidates.contains(raw) {
    candidates
  } else {
    let { first, rest, } = candidates
    { first, rest: [..rest, @engine.Candidate::plain(raw)], }
  }
}

///|
/// 入力中に表示する一覧と、表示している文字列の番号。予測があれば、一覧は予測で、番号は None
fn Live::candidates(self : Live) -> (@engine.Candidates, Int32?) {
  let { text, others, suggestions, .. } = self.result
  let (candidates, index) : (@engine.Candidates, Int32?) = match suggestions {
    [first, .. rest] => ({ first, rest: rest.to_owned(), }, None)
    [] => ({ first: @engine.Candidate::plain(text), rest: others, }, Some(0))
  }
  (with_raw(candidates, self.source.raw), index)
}

///|
/// `raw` に追いついているライブ変換
fn up_to_date(live : Live?, raw : String) -> Live? {
  live.filter(live => live.source.raw == raw)
}

///|
/// 選べる候補の一覧と、表示している候補の番号。未確定文字列が無ければ None。
/// 入力中は、表示している一覧の並びを変えずに、`Engine::convert` の候補のうち一覧に無いものを後ろに加える。予測には加えない。
fn open_candidates(
  state : State,
  engine : &@engine.Engine,
  left : String,
) -> (Source, @engine.Candidates, Int32?)? raise @engine.EngineError {
  match state {
    Empty => None
    Converted(source, candidates, index~) =>
      Some((source, candidates, Some(index)))
    Replaced(source, _) =>
      Some((source, with_raw(engine.convert(source.input()), source.raw), None))
    Composing(raw~, live~) => {
      let live = fresh_live(engine, { left, raw, }, live)
      let (shown, index) = live.candidates()
      guard index is Some(_) else { return Some((live.source, shown, index)) }
      let { first, rest, } = engine.convert(live.source.input())
      Some((live.source, shown.append([first, ..rest]), index))
    }
  }
}

///|
/// `choose` に、候補の数と表示している候補の番号を渡し、返った番号の候補を選ぶ。範囲外の番号では何もしない。
fn select(
  state : State,
  engine : &@engine.Engine,
  left : String,
  choose : (Int32, Int32?) -> Int32,
) -> Step {
  try open_candidates(state, engine, left) catch {
    error => Step::failed(state, error)
  } noraise {
    None => Step::keep(state, handled=false)
    Some((source, candidates, shown)) => {
      let index = choose(candidates.length(), shown)
      if index >= 0 && index < candidates.length() {
        Step::keep(Converted(source, candidates, index~), handled=true)
      } else {
        Step::keep(state, handled=true)
      }
    }
  }
}

///|
pub fn handle(
  state : State,
  engine : &@engine.Engine,
  left : String,
  command : Command,
) -> Step {
  match (state, command) {
    (Empty, Insert(c)) =>
      Step::keep(Composing(raw=c.to_string(), live=None), handled=true)
    (
      Empty,
      Next
      | Previous
      | Expand
      | Commit
      | DeleteBack
      | Cancel
      | Replace(_)
      | Select(_)
      | Accept(_)
      | Exit,
    ) => Step::keep(Empty, handled=false)
    (Composing(raw~, live~), Insert(c)) =>
      Step::keep(Composing(raw="\{raw}\{c}", live~), handled=true)
    (Composing(raw~, live~), ReplaceLast(c)) => {
      let kept = String::from_array(raw.to_array()[:raw.char_length() - 1])
      Step::keep(Composing(raw="\{kept}\{c}", live~), handled=true)
    }
    (Empty | Converted(_) | Replaced(_), ReplaceLast(_)) =>
      Step::keep(state, handled=true)
    (Composing(raw~, ..), Replace(text)) =>
      Step::keep(Replaced({ left, raw, }, text), handled=true)
    (Converted(source, _, ..) | Replaced(source, _), Replace(text)) =>
      Step::keep(Replaced(source, text), handled=true)
    (_, Next) =>
      select(state, engine, left, (count, shown) => {
        shown.map_or(0, i => (i + 1) % count)
      })
    (_, Previous) =>
      select(state, engine, left, (count, shown) => {
        (shown.unwrap_or(0) + count - 1) % count
      })
    (_, Expand) => select(state, engine, left, (_, shown) => shown.unwrap_or(0))
    (Composing(raw~, live~), Select(index)) if up_to_date(live, raw) is Some(_) =>
      select(state, engine, left, (_, _) => index)
    (Converted(_), Select(index)) =>
      select(state, engine, left, (_, _) => index)
    (Converted(_, candidates, ..), Accept(text)) if candidates.contains(text) =>
      Step::committed(text, Empty, handled=true)
    (Composing(raw~, live~), Accept(text)) if up_to_date(live, raw)
      is Some(live) &&
      live.candidates().0.contains(text) =>
      Step::committed(text, Empty, handled=true)
    (Composing(..) | Converted(_) | Replaced(_), Select(_) | Accept(_)) =>
      Step::keep(state, handled=true)
    (Composing(raw~, live~), DeleteBack) =>
      Step::keep(delete_last(engine, left, raw, live), handled=true)
    (Composing(..), Cancel) => Step::keep(Empty, handled=true)
    (Converted(_) | Replaced(_), Insert(c)) =>
      commit(
        state,
        engine,
        left,
        next=Composing(raw=c.to_string(), live=None),
        handled=true,
      )
    (Converted(source, _, ..) | Replaced(source, _), DeleteBack | Cancel) =>
      Step::keep(Composing(raw=source.raw, live=None), handled=true)
    (Composing(..) | Converted(_) | Replaced(_), Commit) =>
      commit(state, engine, left, next=Empty, handled=true)
    (Composing(..) | Converted(_) | Replaced(_), Exit) =>
      commit(state, engine, left, next=Empty, handled=false)
  }
}

///|
/// 打鍵の全体に対するライブ変換の結果を返す関数。未確定文字列が無ければ None
pub fn live(
  state : State,
  engine : &@engine.Engine,
  left : String,
) -> (() -> @engine.Live raise @engine.EngineError)? {
  let (source, live) = match state {
    Empty => return None
    Composing(raw~, live~) => ({ left, raw, }, live)
    Converted(source, _, ..) | Replaced(source, _) => (source, None)
  }
  Some(() => fresh_live(engine, source, live).result)
}

///|
/// 未処理のキーが無いときに UI が呼ぶ。推論が打鍵に追いつかない間、途中の入力の推論を省くために `handle` から分離している。
pub fn idle(
  state : State,
  engine : &@engine.Engine,
  left : String,
) -> State raise @engine.EngineError {
  match state {
    Composing(raw~, live~) =>
      Composing(raw~, live=Some(fresh_live(engine, { left, raw, }, live)))
    Empty | Converted(_) | Replaced(_) => state
  }
}

///|
/// ライブ変換が追いついていない打鍵は、変換済みの文字列の後ろに打鍵のまま表示する。
pub fn view(state : State) -> View {
  match state {
    Empty => Hidden
    Composing(raw~, live~) => {
      let text = match live {
        None => raw
        Some(live) =>
          match raw.strip_prefix(live.source.raw) {
            Some(pending) => "\{live.result.text}\{pending}"
            // Backspace の直後
            None => live.result.text
          }
      }
      Composing(
        text,
        candidates=up_to_date(live, raw).map(live => live.candidates().0),
      )
    }
    Converted(_, candidates, index~) => Converted(candidates, index~)
    Replaced(_, text) => Converted(@engine.Candidates::plain(text, []), index=0)
  }
}
