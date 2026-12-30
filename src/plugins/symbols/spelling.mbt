///|
/// 変換結果の記号 `old` を、好みの表記 `new` に置き換える。
/// 打鍵から作る記号は変えない。zenz は、学習データに多い表記 (`…`) のほうが前後の語を正しく選べる。
pub fn spelling(old~ : String, new~ : String) -> @plugins.TextRule {
  TextRule((_, text) => text.replace_all(old~, new~))
}
