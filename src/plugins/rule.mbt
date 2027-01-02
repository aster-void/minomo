///|
/// すべての答え (候補と予測) に適用する表記の規則。左文脈と変換結果から、表記を直した変換結果を作る。
pub(all) struct TextRule((String, String) -> String)

///|
pub impl ConvertMiddleware for TextRule with fn on_convert(self, request, next~) {
  next(request).map_text(text => (self.0)(request.left, text))
}

///|
/// 押されたキーの動作の置き換え。None なら変えない。
pub(all) struct KeyRule((KeyEvent) -> @core.Command? raise @engine.EngineError)

///|
pub impl KeyMiddleware for KeyRule with fn on_key(self, event, next~) {
  match (self.0)(event) {
    Some(command) => next({ ..event, command, })
    None => next(event)
  }
}

///|
/// 打鍵の加工。左文脈と、打鍵から作った記号の列から、エンジンに渡す記号の列を作る。
pub(all) struct SymbolRule((String, Array[Symbol]) -> Array[Symbol])

///|
pub impl ConvertMiddleware for SymbolRule with fn on_convert(
  self,
  request,
  next~,
) {
  let symbols = (self.0)(request.left, request.symbols)
  next({ ..request, symbols, })
}

///|
/// 候補の追加と並べ替え。内側の層の結果から、候補を作る。
pub(all) struct CandidateRule((Request, Response) -> @engine.Candidates)

///|
pub impl ConvertMiddleware for CandidateRule with fn on_convert(
  self,
  request,
  next~,
) {
  let response = next(request)
  { ..response, candidates: (self.0)(request, response), }
}
