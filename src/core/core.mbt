///|
/// 変換元。`raw` は打鍵そのままで、エンジンには `input` を渡す。
#derive(Eq, Debug)
pub(all) struct Source {
  left : String
  raw : String
}

///|
fn Source::input(self : Source) -> @engine.Input {
  { left: self.left, symbols: @preprocess.preprocess(self.raw), }
}

///|
/// ライブ変換の結果と、その変換元。
#derive(Eq, Debug)
pub(all) struct Live {
  source : Source
  text : String
}

///|
#derive(Eq, Debug)
pub(all) enum State {
  Empty
  Composing(raw~ : String, live~ : Live?)
  Converted(Source, @engine.Candidates, index~ : Int32)
}

///|
#derive(Eq, Debug)
pub(all) enum Key {
  Char(Char)
  Space
  Enter
  Backspace
  Escape
  /// 矢印・Ctrl との組み合わせなど、mushin が解釈しないキー。修飾キー単独は UI が除外する。
  Other
}

///|
/// `handled` が false のキーは、`commit` を確定した後にアプリへ渡す。
/// `error` があっても `commit` は有効 (確定後の `accepted` だけが失敗した場合)。
#derive(Eq, Debug)
pub(all) struct Step {
  state : State
  handled : Bool
  commit : String?
  error : @engine.EngineError?
}

///|
/// UI が描画する内容。
#derive(Eq, Debug)
pub(all) enum View {
  Hidden
  Composing(String)
  Converted(@engine.Candidates, index~ : Int32)
}

///|
fn Step::keep(state : State, handled~ : Bool) -> Step {
  { state, handled, commit: None, error: None, }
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
    _ => {
      let text = engine.live(source.input())
      { source, text: @postprocess.postprocess(source.left, text), }
    }
  }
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
  let (source, output) = match state {
    Empty => return Step::keep(next, handled~)
    Composing(raw~, live~) =>
      try fresh_live(engine, { left, raw, }, live) catch {
        error => return Step::failed(state, error)
      } noraise {
        live => (live.source, live.text)
      }
    Converted(source, candidates, index~) => (source, candidates.at(index))
  }
  let error = try engine.accepted(source.input(), output) catch {
    error => Some(error)
  } noraise {
    _ => None
  }
  { state: next, handled, commit: Some(output), error, }
}

///|
fn postprocess(
  left : String,
  candidates : @engine.Candidates,
) -> @engine.Candidates {
  let apply = text => @postprocess.postprocess(left, text)
  { first: apply(candidates.first), rest: candidates.rest.map(apply), }
}

///|
/// 打鍵のままの候補を最後に加える。
fn with_raw(
  candidates : @engine.Candidates,
  raw : String,
) -> @engine.Candidates {
  let { first, rest, } = candidates
  if first == raw || rest.contains(raw) {
    candidates
  } else {
    { first, rest: [..rest, raw], }
  }
}

///|
pub fn handle(
  state : State,
  engine : &@engine.Engine,
  left : String,
  key : Key,
) -> Step {
  match (state, key) {
    (Empty, Char(c)) =>
      Step::keep(Composing(raw=c.to_string(), live=None), handled=true)
    (Empty, Space | Enter | Backspace | Escape | Other) =>
      Step::keep(Empty, handled=false)
    (Composing(raw~, live~), Char(c)) =>
      Step::keep(Composing(raw="\{raw}\{c}", live~), handled=true)
    (Composing(raw~, ..), Space) => {
      let source : Source = { left, raw, }
      try engine.convert(source.input()) catch {
        error => Step::failed(state, error)
      } noraise {
        candidates =>
          Step::keep(
            Converted(
              source,
              with_raw(postprocess(left, candidates), raw),
              index=0,
            ),
            handled=true,
          )
      }
    }
    (Composing(raw~, live~), Backspace) => {
      let chars = raw.to_array()
      ignore(chars.pop())
      Step::keep(compose(String::from_array(chars), live), handled=true)
    }
    (Composing(..), Escape) => Step::keep(Empty, handled=true)
    (Converted(_), Char(c)) =>
      commit(
        state,
        engine,
        left,
        next=Composing(raw=c.to_string(), live=None),
        handled=true,
      )
    (Converted(source, candidates, index~), Space) =>
      Step::keep(
        Converted(source, candidates, index=(index + 1) % candidates.length()),
        handled=true,
      )
    (Converted(source, _, ..), Backspace | Escape) =>
      Step::keep(Composing(raw=source.raw, live=None), handled=true)
    (Composing(..) | Converted(_), Enter) =>
      commit(state, engine, left, next=Empty, handled=true)
    (Composing(..) | Converted(_), Other) =>
      commit(state, engine, left, next=Empty, handled=false)
  }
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
    Empty | Converted(_) => state
  }
}

///|
/// ライブ変換が追いついていない打鍵は、変換済みの文字列の後ろに打鍵のまま表示する。
pub fn view(state : State) -> View {
  match state {
    Empty => Hidden
    Composing(raw~, live=None) => Composing(raw)
    Composing(raw~, live=Some(live)) =>
      match raw.strip_prefix(live.source.raw) {
        Some(pending) => Composing("\{live.text}\{pending}")
        // Backspace の直後
        None => Composing(live.text)
      }
    Converted(_, candidates, index~) => Converted(candidates, index~)
  }
}
