///|
/// 語を探す、記号列の 1 つの位置
pub struct Position {
  dictionary : @dictionary.Dictionary
  /// `at` を含む区間の終わりまでの記号列。`crosses_spaces` の `EdgeSource` には、打鍵の全体
  symbols : ArrayView[Char]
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
  symbols : ArrayView[Char],
  at : Int32,
  unfinished~ : Bool,
  names~ : Bool,
) -> Position {
  {
    dictionary,
    symbols,
    at,
    unfinished,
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
/// `EdgeSource` の結果
pub(all) struct Found {
  edges : Array[Edge]
  /// 結果を求めるために読んだ範囲の終わり。前回の途中結果を引き継ぐかどうかを決めるので、これより後ろの記号が変わっても、結果は変わってはいけない
  read : Int32
  /// ほかの `EdgeSource` の語を使わないか
  is_only : Bool
}

///|
/// ある位置から始まる語を出すルール。ほかの `EdgeSource` には依存させない。
pub(all) struct EdgeSource {
  /// 区間の終わりを越える語 (`Claude Code`) を出すか
  crosses_spaces : Bool
  find : (Position) -> Found
}

///|
/// 区間の中の語だけを出すルール
pub fn EdgeSource::in_chunk(
  find : (Position) -> (Array[Edge], Int32),
) -> EdgeSource {
  {
    crosses_spaces: false,
    find: position => {
      let (edges, read) = find(position)
      { edges, read, is_only: false, }
    },
  }
}

///|
/// 区間 `symbols[:end]` の `at` から始まる語すべて。`position` の `symbols` は区間の終わりまで、`whole` は打鍵の全体
pub fn find_all(
  sources : ArrayView[EdgeSource],
  position : Position,
  whole : ArrayView[Char],
) -> (Array[Edge], Int32) {
  let end = position.symbols.length()
  let edges = []
  let mut read = position.at
  for source in sources {
    let found = if source.crosses_spaces {
      (source.find)({ ..position, symbols: whole, })
    } else {
      let found = (source.find)(position)
      // 空白で終わる区間の終わりは、続きを打っても変わらない
      if end < whole.length() {
        { ..found, read: @cmp.minimum(found.read, end + 1), }
      } else {
        found
      }
    }
    if found.is_only {
      return (found.edges, found.read)
    }
    edges.append(found.edges)
    read = @cmp.maximum(read, found.read)
  }
  (edges, read)
}
