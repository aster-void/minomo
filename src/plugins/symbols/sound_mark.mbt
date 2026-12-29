///|
/// かな入力の `゛`・`゜` を、直前のかなとまとめる (`か゛` → が)。
pub(all) struct SoundMark {}

///|
pub impl @plugins.Plugin for SoundMark with fn on_convert(_, request, next~) {
  let out : Array[@plugins.Symbol] = []
  for symbol in request.symbols {
    match (out.last(), symbol.first_char()) {
      (Some(base), '゛' | '゜' as mark) if marked(base.first_char(), mark)
        is Some(kana) =>
        out[out.length() - 1] = @plugins.Symbol::merge(
          [base, symbol],
          kana.to_string(),
        )
      _ => out.push(symbol)
    }
  }
  next({ ..request, symbols: out, })
}

///|
/// `base` に `mark` を付けたかな。清音の次に濁音、その次に半濁音の文字コードが並ぶ。
fn marked(base : Char, mark : Char) -> Char? {
  let offset = match (base, mark) {
    ('う', '゛') => return Some('ゔ')
    ('は' | 'ひ' | 'ふ' | 'へ' | 'ほ', '゜') => 2
    (
      'か'
      | 'き'
      | 'く'
      | 'け'
      | 'こ'
      | 'さ'
      | 'し'
      | 'す'
      | 'せ'
      | 'そ'
      | 'た'
      | 'ち'
      | 'つ'
      | 'て'
      | 'と'
      | 'は'
      | 'ひ'
      | 'ふ'
      | 'へ'
      | 'ほ',
      '゛',
    ) => 1
    _ => return None
  }
  Some((base.to_int() + offset).unsafe_to_char())
}
