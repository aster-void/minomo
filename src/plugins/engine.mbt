///|
/// `preprocess` と `postprocess` を適用するエンジン
priv struct Plugged {
  engine : &@engine.Engine
  plugins : Array[&Plugin]
}

///|
/// `engine` の入力と変換結果を `plugins` で加工する。
pub fn plug(
  engine : &@engine.Engine,
  plugins : Array[&Plugin],
) -> &@engine.Engine {
  Plugged::{ engine, plugins, }
}

///|
/// 打鍵から、エンジンに渡す記号列を作る。
pub fn preprocess(plugins : Array[&Plugin], symbols : String) -> String {
  plugins.fold(init=symbols, (symbols, plugin) => plugin.preprocess(symbols))
}

///|
fn Plugged::preprocess(self : Plugged, input : @engine.Input) -> @engine.Input {
  { ..input, symbols: preprocess(self.plugins, input.symbols), }
}

///|
/// 加工した記号列での位置を、打鍵での位置に直す。
fn Plugged::typed_ends(
  self : Plugged,
  typed : String,
  symbols : String,
  ends : Array[Int32],
) -> Array[Int32] {
  let typed = typed.to_array()
  if typed.length() == symbols.char_length() {
    return ends
  }
  // 加工した長さが同じなら、長いほうの打鍵 (`->` の `-` でなく `->`) を区切りにする
  let typed_ends : Map[Int32, Int32] = Map([])
  for end in 0..<typed.length() {
    let symbols = preprocess(self.plugins, String::from_array(typed[:end]))
    typed_ends[symbols.char_length()] = end
  }
  typed_ends[symbols.char_length()] = typed.length()
  ends.filter_map(end => typed_ends.get(end))
}

///|
fn Plugged::postprocess(self : Plugged, left : String, text : String) -> String {
  self.plugins.fold(init=text, (text, plugin) => plugin.postprocess(left~, text))
}

///|
fn Plugged::is_literal(self : Plugged, input : @engine.Input) -> Bool {
  self.plugins.any(plugin => plugin.is_literal(input.symbols))
}

///|
impl @engine.Engine for Plugged with fn reading(self, input) {
  if self.is_literal(input) {
    return input.symbols
  }
  self.postprocess(input.left, self.engine.reading(self.preprocess(input)))
}

///|
impl @engine.Engine for Plugged with fn live(self, input) {
  if self.is_literal(input) {
    let length = input.symbols.char_length()
    return { text: input.symbols, ends: Array::makei(length, i => i + 1), }
  }
  let symbols = preprocess(self.plugins, input.symbols)
  let { text, ends, } = self.engine.live({ ..input, symbols, })
  {
    text: self.postprocess(input.left, text),
    ends: self.typed_ends(input.symbols, symbols, ends),
  }
}

///|
impl @engine.Engine for Plugged with fn convert(self, input) {
  if self.is_literal(input) {
    return { first: input.symbols, rest: [], }
  }
  let { first, rest, } = self.engine.convert(self.preprocess(input))
  {
    first: self.postprocess(input.left, first),
    rest: rest.map(text => self.postprocess(input.left, text)),
  }
}

///|
impl @engine.Engine for Plugged with fn accepted(self, input, output) {
  if self.is_literal(input) {
    return
  }
  self.engine.accepted(self.preprocess(input), output)
}
