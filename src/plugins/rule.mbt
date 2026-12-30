///|
/// すべての答え (候補と予測) に適用する表記の規則。左文脈と変換結果から、表記を直した変換結果を作る。
pub(all) struct TextRule((String, String) -> String)

///|
pub impl Plugin for TextRule with fn on_convert(self, request, next~) {
  next(request).map_text(text => (self.0)(request.left, text))
}

///|
/// 押されたキーの動作の置き換え。None なら変えない。
pub(all) struct KeyRule((KeyEvent) -> @core.Command? raise @engine.EngineError)

///|
pub impl Plugin for KeyRule with fn on_key(self, event, next~) {
  match (self.0)(event) {
    Some(command) => next({ ..event, command, })
    None => next(event)
  }
}
