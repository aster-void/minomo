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
fn Plugged::postprocess(self : Plugged, left : String, text : String) -> String {
  self.plugins.fold(init=text, (text, plugin) => plugin.postprocess(left~, text))
}

///|
impl @engine.Engine for Plugged with fn reading(self, input) {
  self.postprocess(input.left, self.engine.reading(self.preprocess(input)))
}

///|
impl @engine.Engine for Plugged with fn live(self, input) {
  self.postprocess(input.left, self.engine.live(self.preprocess(input)))
}

///|
impl @engine.Engine for Plugged with fn convert(self, input) {
  let { first, rest, } = self.engine.convert(self.preprocess(input))
  {
    first: self.postprocess(input.left, first),
    rest: rest.map(text => self.postprocess(input.left, text)),
  }
}

///|
impl @engine.Engine for Plugged with fn accepted(self, input, output) {
  self.engine.accepted(self.preprocess(input), output)
}
