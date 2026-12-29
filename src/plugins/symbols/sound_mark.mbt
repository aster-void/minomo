///|
/// かな入力の `゛`・`゜` を、直前のかなとまとめる (`か゛` → が)。
pub(all) struct SoundMark {}

///|
pub impl @plugins.Plugin for SoundMark with fn preprocess(_, symbols) {
  let out : Array[Char] = []
  for c in symbols {
    match (out.last(), c) {
      (Some(base), '゛' | '゜') if marked(base, c) is Some(kana) =>
        out[out.length() - 1] = kana
      _ => out.push(c)
    }
  }
  String::from_array(out)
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
