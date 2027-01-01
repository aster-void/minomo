///|
/// エンジンに渡す記号 1 つと、その元の打鍵。`->` を打って作った `→` の `typed` は `->`。
#derive(Eq, Debug)
pub(all) struct Symbol {
  /// 1 文字以上。結合文字を含む記号は 2 文字以上になる
  text : String
  typed : String
}

///|
/// 加工していない打鍵
pub fn typed_symbols(typed : String) -> Array[Symbol] {
  typed.to_array().map(c => { text: c.to_string(), typed: c.to_string(), })
}

///|
/// 隣り合う記号を、1 つの記号 `text` にまとめる。
pub fn Symbol::merge(symbols : ArrayView[Symbol], text : String) -> Symbol {
  { text, typed: symbols.map(s => s.typed).join(""), }
}

///|
pub fn Symbol::first_char(self : Symbol) -> Char {
  self.text.get_char(0).unwrap()
}

///|
/// 変換の用途
#derive(Eq, Debug)
pub(all) enum Purpose {
  /// `@engine.Engine::live`
  Live
  /// 変換キーで選ぶ候補。`@engine.Engine::convert`
  Candidates
}

///|
#derive(Eq, Debug)
pub(all) struct Request {
  left : String
  symbols : Array[Symbol]
  purpose : Purpose
}

///|
pub fn Request::typed(self : Request) -> String {
  self.symbols.map(s => s.typed).join("")
}

///|
pub(all) struct Response {
  /// エンジンが受け取った記号の列。内側のプラグインによる加工を含む
  symbols : Array[Symbol]
  /// 用途が `Live` なら、`rest` は `@engine.Live` の `others`
  candidates : @engine.Candidates
  /// `@engine.Live` の `suggestions`。用途が `Live` 以外なら空
  suggestions : Array[@engine.Candidate]
  /// 打鍵を、Backspace で削除する単位に区切る位置 (打鍵の文字数)。用途が `Live` 以外なら空
  ends : Array[Int32]
  /// `@engine.Live` の `reading`。用途が `Live` 以外なら空
  reading : String
}

///|
/// 候補だけの結果
pub fn Response::new(
  symbols : Array[Symbol],
  candidates : @engine.Candidates,
) -> Response {
  { symbols, candidates, suggestions: [], ends: [], reading: "", }
}

///|
/// エンジンが受け取った記号の列の全体を、かなにしたもの
pub fn Response::kana(self : Response) -> String {
  @romaji.to_kana(text(self.symbols).to_array())
}

///|
/// 候補・予測・読みの文字列を加工する。説明は変えない。
pub fn Response::map_text(self : Response, f : (String) -> String) -> Response {
  let apply = (c : @engine.Candidate) => { ..c, text: f(c.text), }
  let { first, rest, } = self.candidates
  {
    ..self,
    candidates: { first: apply(first), rest: rest.map(apply), },
    suggestions: self.suggestions.map(apply),
    reading: f(self.reading),
  }
}

///|
pub type Convert = (Request) -> Response raise @engine.EngineError
