///|
/// `on_convert` を適用したエンジン
priv struct Plugged {
  engine : &@engine.Engine
  plugins : Array[&Plugin]
}

///|
/// `engine` の変換を `plugins` で包む。
pub fn plug(
  engine : &@engine.Engine,
  plugins : Array[&Plugin],
) -> &@engine.Engine {
  Plugged::{ engine, plugins, }
}

///|
/// 先頭の要素を最も外側にして、`innermost` を包む。
fn wrap(plugins : Array[&Plugin], innermost : Convert) -> Convert {
  plugins.rev_fold(init=innermost, (next, plugin) => {
    request => plugin.on_convert(request, next~)
  })
}

///|
fn text(symbols : Array[Symbol]) -> String {
  symbols.map(s => s.text).join("")
}

///|
/// 打鍵から作った、エンジンに渡す記号列。変換しない打鍵なら None
pub fn preprocess(
  plugins : Array[&Plugin],
  typed : String,
) -> String? raise @engine.EngineError {
  let mut received = false
  let convert = wrap(plugins, request => {
    received = true
    {
      symbols: request.symbols,
      candidates: @engine.Candidates::plain("", []),
      suggestions: [],
      ends: [],
    }
  })
  let { symbols, .. } = convert({
    left: "",
    symbols: typed_symbols(typed),
    purpose: Reading,
  })
  if received {
    Some(text(symbols))
  } else {
    None
  }
}

///|
/// 記号列での位置を、打鍵での位置に直す。1 つの記号の途中は、区切りにしない。
fn typed_ends(symbols : Array[Symbol], ends : Array[Int32]) -> Array[Int32] {
  let positions : Map[Int32, Int32] = Map([])
  let mut at = 0
  let mut typed_at = 0
  for symbol in symbols {
    at += symbol.text.char_length()
    typed_at += symbol.typed.char_length()
    positions[at] = typed_at
  }
  ends.filter_map(end => positions.get(end))
}

///|
fn Plugged::run(
  self : Plugged,
  input : @engine.Input,
  purpose : Purpose,
) -> Response raise @engine.EngineError {
  let convert = wrap(self.plugins, request => {
    let { left, symbols, purpose, } = request
    let input : @engine.Input = { left, symbols: text(symbols), }
    let plain = text => @engine.Candidates::plain(text, [])
    match purpose {
      Live => {
        let { text, ends, others, suggestions, } = self.engine.live(input)
        let first = @engine.Candidate::plain(text)
        {
          symbols,
          candidates: { first, rest: others, },
          suggestions,
          ends: typed_ends(symbols, ends),
        }
      }
      Candidates =>
        {
          symbols,
          candidates: self.engine.convert(input),
          suggestions: [],
          ends: [],
        }
      Reading =>
        {
          symbols,
          candidates: plain(self.engine.reading(input)),
          suggestions: [],
          ends: [],
        }
    }
  })
  convert({ left: input.left, symbols: typed_symbols(input.symbols), purpose, })
}

///|
impl @engine.Engine for Plugged with fn reading(self, input) {
  self.run(input, Reading).candidates.first.text
}

///|
impl @engine.Engine for Plugged with fn live(self, input) {
  let { candidates, suggestions, ends, .. } = self.run(input, Live)
  { text: candidates.first.text, ends, others: candidates.rest, suggestions, }
}

///|
impl @engine.Engine for Plugged with fn convert(self, input) {
  self.run(input, Candidates).candidates
}

///|
impl @engine.Engine for Plugged with fn accepted(self, input, output) {
  if preprocess(self.plugins, input.symbols) is Some(symbols) {
    self.engine.accepted({ ..input, symbols, }, output)
  }
}

///|
impl @engine.Engine for Plugged with fn is_english(self, text) {
  self.engine.is_english(text)
}
