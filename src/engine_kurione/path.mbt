///|
/// 濁点・半濁点・小書きの付け忘れを補った変換に、補った数によらず 1 度だけ足すコスト。1 語だけの正しい打鍵を直さないようにする。
/// 2000・3000・4000 で、辞書の低コストの 3000 語のうち変換が変わる語は 33・12・5 語、濁点を 15% 落とした 159 文の正解は 110・98・81 文。2000 では `きよう` が「今日」になる。
const FIRST_MODIFIED_COST : Int32 = 3000

///|
/// 文頭から途中までの変換
priv struct Path {
  cost : Int32
  /// 最後の語の右品詞
  right : @dictionary.PartOfSpeech
  text : String
  words : Words
  /// `Modified` の語があるか
  is_modified : Bool
}

///|
/// 1 語も無い変換
let empty : Path = {
  cost: 0,
  right: @dictionary.boundary,
  text: "",
  words: Start,
  is_modified: false,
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
/// 最後の 3 語までのうち、`surface` と共起する語の組の、引くコストの最大
fn Path::collocation_bonus(
  self : Path,
  dictionary : @dictionary.Dictionary,
  surface : String,
) -> Int32 {
  let mut bonus = 0
  let mut rest = self.words
  let mut count = 0
  while count < 3 && rest is Word(edge, previous~) {
    bonus = @cmp.maximum(
      bonus,
      dictionary.collocation(edge.reading, edge.token.surface, surface),
    )
    rest = previous
    count += 1
  }
  bonus
}

///|
fn Path::append_word(
  self : Path,
  dictionary : @dictionary.Dictionary,
  word : Edge,
) -> Path {
  let { left, right, cost, surface, } = word.token
  let is_modified = word.correction is Modified
  let before = if is_modified { self.before_modified() } else { self }
  let bonus = self.collocation_bonus(dictionary, surface)
  {
    cost: before.cost + dictionary.connection(self.right, left) + cost - bonus,
    right,
    text: self.text + surface,
    words: Word(word, previous=self.words),
    is_modified: self.is_modified || is_modified,
  }
}

///|
/// 後ろに `Modified` の語をつなぐ変換。最初の 1 語なら `FIRST_MODIFIED_COST` を足す。
fn Path::before_modified(self : Path) -> Path {
  if self.is_modified {
    self
  } else {
    { ..self, cost: self.cost + FIRST_MODIFIED_COST, }
  }
}

///|
/// 最後の語の終わりの種類
fn Path::last_right(self : Path) -> @lattice.Right {
  match self.words {
    Start => Empty
    Word(edge, ..) => edge.right()
  }
}
