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
  text : String
  /// Backspace で戻る位置。`@engine.Live` の `ends`
  ends : Array[Int32]
  /// `@engine.Live` の `others`
  others : Array[@engine.Candidate]
  suggestions : Array[@engine.Candidate]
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
  /// 変換する。打鍵の末尾の空白 1 つは、除いてから変換する。変換中なら、次の候補を選ぶ。
  Convert
  Commit
  /// 入力中なら打鍵を削除し、変換中なら入力中に戻る。
  DeleteBack
  /// 入力中なら打鍵を破棄し、変換中なら入力中に戻る。
  Cancel
  /// 未確定文字列の表示を置き換える。続く `Commit` などで、この文字列を確定する。
  Replace(String)
  /// 指定した番号の候補を選ぶ。入力中なら、予測を候補にして変換中に進む。範囲外の番号では何もしない。
  Select(Int32)
  /// 表示している候補か予測を確定する。表示が打鍵に追いついていないか、候補に無い文字列なら、何もしない。
  Accept(String)
  /// 確定して、押されたキーをアプリに渡す。
  Exit
}

///|
/// `handled` が false なら、押されたキーは、`commit` を確定した後にアプリへ渡す。
/// `error` があっても `commit` は有効 (確定後の `accepted` だけが失敗した場合)。
#derive(Eq, Debug)
pub(all) struct Step {
  state : State
  handled : Bool
  commit : String?
  error : @engine.EngineError?
}

///|
/// UI が描画する内容。`Composing` の `suggestions` は、表示している文字列に対する予測
#derive(Eq, Debug)
pub(all) enum View {
  Hidden
  /// `candidates` は、変換キーを押さずに選べる候補。表示が打鍵に追いついていなければ None
  Composing(
    String,
    candidates~ : @engine.Candidates?,
    suggestions~ : Array[@engine.Candidate],
  )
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
      let { text, ends, others, suggestions, } = engine.live(source.input())
      { source, text, ends, others, suggestions, }
    }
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
    end = l.ends.iter().filter(e => e <= end).last().unwrap_or(0)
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
  let (source, output) = match state {
    Empty => return Step::keep(next, handled~)
    Composing(raw~, live~) =>
      try fresh_live(engine, { left, raw, }, live) catch {
        error => return Step::failed(state, error)
      } noraise {
        live => (live.source, live.text)
      }
    Converted(source, candidates, index~) => (source, candidates.at(index).text)
    Replaced(source, text) => (source, text)
  }
  let error = try engine.accepted(source.input(), output) catch {
    error => Some(error)
  } noraise {
    _ => None
  }
  { state: next, handled, commit: Some(output), error, }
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
/// 打鍵の全体に対する候補
fn Live::candidates(self : Live) -> @engine.Candidates {
  let first = @engine.Candidate::plain(self.text)
  with_raw({ first, rest: self.others, }, self.source.raw)
}

///|
/// `raw` に対する予測。ライブ変換が追いついていなければ空
fn Live::suggestions_for(self : Live, raw : String) -> Array[@engine.Candidate] {
  if self.source.raw == raw {
    self.suggestions
  } else {
    []
  }
}

///|
/// 変換する。失敗したら `state` のままにする。
fn convert(state : State, engine : &@engine.Engine, source : Source) -> Step {
  try engine.convert(source.input()) catch {
    error => Step::failed(state, error)
  } noraise {
    candidates => {
      let candidates = with_raw(candidates, source.raw)
      Step::keep(Converted(source, candidates, index=0), handled=true)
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
      Convert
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
    (Converted(source, candidates, ..), Select(index)) if index >= 0 &&
      index < candidates.length() =>
      Step::keep(Converted(source, candidates, index~), handled=true)
    (Composing(raw~, live=Some(live)), Select(index)) if live.suggestions_for(
        raw,
      )
      is [first, .. rest] &&
      index >= 0 &&
      index <= rest.length() => {
      let candidates = with_raw({ first, rest: rest.to_owned(), }, raw)
      Step::keep(Converted(live.source, candidates, index~), handled=true)
    }
    (Converted(source, candidates, ..), Accept(text)) if candidates.contains(
        text,
      ) =>
      commit(Replaced(source, text), engine, left, next=Empty, handled=true)
    (Composing(raw~, live=Some(live)), Accept(text)) if live.source.raw == raw &&
      (
        live.candidates().contains(text) ||
        live.suggestions.any(c => c.text == text)
      ) =>
      commit(
        Replaced(live.source, text),
        engine,
        left,
        next=Empty,
        handled=true,
      )
    (Composing(..) | Converted(_) | Replaced(_), Select(_) | Accept(_)) =>
      Step::keep(state, handled=true)
    (Composing(raw~, ..), Convert) => {
      let raw = match raw.strip_suffix(" ") {
        Some(rest) if rest != "" => rest.to_owned()
        _ => raw
      }
      convert(state, engine, { left, raw, })
    }
    (Replaced(source, _), Convert) => convert(state, engine, source)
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
    (Converted(source, candidates, index~), Convert) =>
      Step::keep(
        Converted(source, candidates, index=(index + 1) % candidates.length()),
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
/// 入力中なら、打鍵の全体に対するライブ変換の結果を返す関数
pub fn live(
  state : State,
  engine : &@engine.Engine,
  left : String,
) -> (() -> String raise @engine.EngineError)? {
  guard state is Composing(raw~, live~) else { return None }
  Some(() => fresh_live(engine, { left, raw, }, live).text)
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
            Some(pending) => "\{live.text}\{pending}"
            // Backspace の直後
            None => live.text
          }
      }
      Composing(
        text,
        candidates=live
          .filter(live => live.source.raw == raw)
          .map(live => live.candidates()),
        suggestions=live.map_or([], live => live.suggestions_for(raw)),
      )
    }
    Converted(_, candidates, index~) => Converted(candidates, index~)
    Replaced(_, text) => Converted(@engine.Candidates::plain(text, []), index=0)
  }
}
