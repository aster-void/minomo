///|
/// 文頭から途中までの変換
priv struct Path {
  cost : Int32
  /// 最後の語の右品詞
  right : @dictionary.PartOfSpeech
  text : String
  words : Words
}

///|
/// 1 語も無い変換
let empty : Path = {
  cost: 0,
  right: @dictionary.boundary,
  text: "",
  words: Start,
}

///|
/// 語の列。多くの変換で前半を共有するので、後ろからたどる。
priv enum Words {
  Start
  Word(Edge, previous~ : Words)
}

///|
fn Words::to_array(self : Words) -> Array[Edge] {
  let words = []
  for rest = self; rest is Word(edge, previous~); rest = previous {
    words.push(edge)
  }
  words.rev_in_place()
  words
}

///|
fn Path::reading(self : Path) -> String {
  self.words.to_array().map(word => word.reading).join("")
}

///|
/// `Edge` の `ends` を、文頭から並べる。
fn Path::ends(self : Path) -> Array[Int32] {
  self.words.to_array().iter().flat_map(word => word.ends.iter()).to_array()
}

///|
fn Words::contains(self : Words, reading : String, surface : String) -> Bool {
  for rest = self; rest is Word(edge, previous~); rest = previous {
    if edge.token.surface == surface && edge.reading == reading {
      return true
    }
  }
  false
}

///|
fn Path::append_word(
  self : Path,
  dictionary : @dictionary.Dictionary,
  word : Edge,
) -> Path {
  let { left, right, cost, surface, } = word.token
  {
    cost: self.cost + dictionary.connection(self.right, left) + cost,
    right,
    text: self.text + surface,
    words: Word(word, previous=self.words),
  }
}

///|
priv enum Kind {
  Japanese
  English
  /// 末尾の、打ちかけのローマ字
  Pending
  /// 打ち間違いを 1 か所直した、日本語の語
  Corrected
  /// 打ち間違いを 1 か所直した英単語
  CorrectedEnglish
  /// ほかに解釈が無い、小文字 1 文字
  Letter
  /// 打鍵の空白
  Space
}

///|
/// 記号列の途中から `end` までの語
priv struct Edge {
  end : Int32
  token : @dictionary.Token
  /// 日本語の語はかな、英単語は `token.surface` と同じ表記
  reading : String
  kind : Kind
  /// 語の中を、かな 1 つか英字 1 文字に区切る位置。最後は `end`
  ends : Array[Int32]
}

///|
fn text(words : ArrayView[Edge]) -> String {
  words.iter().map(word => word.token.surface).join("")
}

///|
fn is_letter(c : Char?) -> Bool {
  c is Some('a'..<='z' | 'A'..<='Z')
}
