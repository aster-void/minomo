///|
/// 語を探す、記号列の 1 つの位置
pub struct Position {
  dictionary : @dictionary.Dictionary
  /// `at` を含む区間の終わりまでの記号列
  symbols : ArrayView[Char]
  /// 空白の後ろも含む、記号列の全体
  whole : ArrayView[Char]
  at : Int32
  /// `symbols` の末尾が、打っている途中か
  unfinished : Bool
  /// 英単語を辞書の表記にするか
  names : Bool
  /// 英単語とみなすかどうかを、日本語の語のコストと比べて決める `EdgeSource` と共有する
  japanese : Lazy[Japanese]
}

///|
pub fn Position::new(
  dictionary : @dictionary.Dictionary,
  whole : ArrayView[Char],
  chunk_end : Int32,
  at : Int32,
  unfinished~ : Bool,
  names~ : Bool,
) -> Position {
  let symbols = whole[:chunk_end]
  {
    dictionary,
    symbols,
    whole,
    at,
    unfinished: unfinished && chunk_end == whole.length(),
    names,
    japanese: Lazy(() => Japanese::look_up(dictionary, symbols, at)),
  }
}

///|
/// パスと URL の区切りの隣の綴り (`/minomo/`) か。日本語として読まない。`.` の前は、日本語のこともある (`設定を.toml に`)
pub fn Position::is_path_part(self : Position, end : Int32) -> Bool {
  let { symbols, at, .. } = self
  symbols[at].is_ascii_lowercase() &&
  (symbols.get(at - 1) == Some('/') || symbols.get(end) == Some('/'))
}

///|
/// ある位置から始まる語を出すルール。ほかの `EdgeSource` には依存させない。
pub(all) struct EdgeSource((Position) -> Array[Edge])
