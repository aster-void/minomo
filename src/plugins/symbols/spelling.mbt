///|
/// 変換結果の記号を、好みの表記に置き換える。`table` は、置き換える前と後の組。
/// 打鍵から作る記号は変えない。zenz は、学習データに多い表記 (`…`) のほうが前後の語を正しく選べる。
pub(all) struct Spelling {
  table : Array[(String, String)]
}

///|
pub impl @plugins.Plugin for Spelling with fn on_convert(self, request, next~) {
  next(request).map_text(text => {
    self.table.fold(init=text, (text, entry) => {
      text.replace_all(old=entry.0, new=entry.1)
    })
  })
}
