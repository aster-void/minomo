///|
/// 各位置に残す、右品詞の種類の数。1 位だけを求めるなら 4〜8 で足りるが、zenz に渡す候補に正解を残すには足りない。
const BEAM : Int32 = 16

///|
/// 漢字を含む語が、前にある語と読みも表記も同じときに、1 語ごとに下げるコスト。`この文を、あの分を` より `この文を、あの文を` を優先する。
/// 同音異義語を並べた文 (`紙の本と髪の上`) もあるので、僅差のときだけ順位が変わる大きさにする。
const REPEATED_COST : Int32 = 800

///|
/// 左文脈と表記が同じ、固有名詞 (`齋藤`) とかなの語 (`たしかに`) の、下げるコスト
const SAME_AS_LEFT_COST : Int32 = 800

///|
/// 左文脈と表記を揃える、かなの語の最小の長さ。`あと`・`とき` のような短い語は、書く人の好みでなく文法で表記が変わる。
const SAME_AS_LEFT_KANA : Int32 = 3

///|
/// 右品詞ごとに残す変換の数。文末が `。` の文は最後の右品詞が 1 種類なので、`CANDIDATES` より少ないと、候補の数もこの数までに減る。
const PATHS_PER_PART : Int32 = CANDIDATES

///|
/// `splits_english` の語のつなぎ方のコスト。ほかの解釈が無いことがあるので、禁止はしない。
const SPLIT_ENGLISH_COST : Int32 = 20000

///|
/// `is_unfinished_kana` の略語のコスト。打ちかけのローマ字の解釈と同じ高さになる。
const UNFINISHED_KANA_COST : Int32 = 16000

///|
/// コストの低い順に最大 `limit` 個を保つ `kept` に、`path` を加える。同じ文字列は、コストの低い方だけを残す。
fn insert(kept : Array[Path], path : Path, limit : Int32) -> Unit {
  let mut at = kept.length()
  while at > 0 && kept[at - 1].cost > path.cost {
    at -= 1
  }
  if at == limit {
    return
  }
  match kept.search_by(k => k.text == path.text) {
    Some(i) if i < at => return
    Some(i) => ignore(kept.remove(i))
    None => if kept.length() == limit { ignore(kept.pop()) }
  }
  kept.insert(at, path)
}

///|
/// `paths` の後ろに、左品詞が `left` の語をつなぐ連接コストを足し、低い順に最大 `limit` 個にする。
fn connect(
  dictionary : @dictionary.Dictionary,
  paths : Iter[Path],
  left : @dictionary.PartOfSpeech,
  limit : Int32,
) -> Array[Path] {
  let kept = []
  for path in paths {
    let cost = path.cost + dictionary.connection(path.right, left)
    insert(kept, { ..path, cost, }, limit)
  }
  kept
}

///|
/// 同じ位置に届いた変換。右品詞ごとに最大 `PATHS_PER_PART` 個を、コストの低い順に持つ。
priv struct Reached(Map[@dictionary.PartOfSpeech, Array[Path]])

///|
/// 長さ `length` の記号列の、すべての位置
fn Reached::all(length : Int32) -> Array[Reached] {
  Array::makei(length + 1, _ => Reached(Map([])))
}

///|
fn Reached::paths(self : Reached) -> Iter[Path] {
  self.0.values().flat_map(group => group.iter())
}

///|
/// 右品詞を、コストの低い順に最大 `BEAM` 種類に絞る。
fn Reached::prune(self : Reached) -> Array[Path] {
  // `limits` ですべて捨てると、空のグループが残る
  let groups = self.0.values().filter(group => !(group is [])).to_array()
  groups.sort_by((a, b) => a[0].cost.compare(b[0].cost))
  let kept = []
  for group in groups.iter().take(BEAM) {
    kept.append(group)
  }
  kept
}

///|
/// 記号列の 1 つの位置についての、探索の途中結果
priv struct Column {
  /// この位置までの変換
  paths : Array[Path]
  /// この位置から始まる語
  edges : Array[Edge]
  /// `edges` のために読んだ範囲の終わり
  read : Int32
}

///|
/// 記号列を変換の候補にする探索。打鍵ごとの記号列は前回と先頭の大部分が一致するので、変わらない位置の途中結果を引き継ぐ。
priv struct Search {
  dictionary : @dictionary.Dictionary
  /// 英単語を辞書の表記にするか
  names : Bool
  /// 前回の左文脈
  mut left : String
  /// 前回の記号列を、英語の文の続きとみなしたか
  mut in_english : Bool
  /// 記号列を、打っている途中とみなすか。結果が変わるのは、記号列の末尾まで読む語だけ
  mut unfinished : Bool
  /// 前回の記号列
  mut symbols : Array[Char]
  mut chunks : Array[Chunk]
  /// 前回の記号列の、位置ごとの途中結果。最後は、記号列の末尾
  columns : Array[Column]
  /// 前回の `correct` の、直した打ち間違いの数ごと・位置ごとの途中結果。`edges` は、打ち間違いを直した語
  corrected : Array[Array[Column]]
  /// 前回の `correct` の `limits`
  mut limits : Array[Int32]
}

///|
fn Search::new(
  dictionary : @dictionary.Dictionary,
  names~ : Bool = true,
) -> Search {
  {
    dictionary,
    names,
    left: "",
    in_english: false,
    unfinished: true,
    symbols: [],
    chunks: [],
    columns: [],
    corrected: [],
    limits: [],
  }
}

///|
/// 記号列全体の変換を、コストの低い順に最大 `limit` 個返す。`in_english` は、記号列を英語の文の続きとみなすか。`symbols` が空でなければ、必ず 1 個以上ある。
fn Search::run(
  self : Search,
  symbols : Array[Char],
  limit : Int32,
  left~ : String = "",
  unfinished~ : Bool = true,
  in_english~ : Bool = false,
) -> Array[Path] {
  if left != self.left || in_english != self.in_english {
    self.columns.clear()
    self.chunks = []
  }
  let mut same = 0
  while symbols.get(same) is Some(c) && self.symbols.get(same) == Some(c) {
    same += 1
  }
  let chunks = chunks(
    self.dictionary,
    symbols,
    self.chunks,
    same,
    unfinished~,
    in_english~,
  )
  let start = self.keep_unchanged(symbols, chunks, same)
  self.left = left
  self.in_english = in_english
  self.unfinished = unfinished
  self.symbols = symbols.copy()
  self.chunks = chunks
  // `start` より前は、引き継いだ途中結果に含まれるので空のまま
  let reached = Reached::all(symbols.length())
  let limits = Array::makei(symbols.length() + 1, at => {
    if at < start {
      @int.MIN_VALUE
    } else {
      @int.MAX_VALUE
    }
  })
  if start == 0 {
    reached[0].0[@dictionary.boundary] = [empty]
  }
  let mut chunk = 0
  for at in 0..<symbols.length() {
    if at > chunks[chunk].end {
      chunk += 1
    }
    if at >= start {
      let paths = reached[at].prune()
      let (edges, read) = if paths is [] {
        ([], at)
      } else if symbols[at] == ' ' {
        ([space(at)], at + 1)
      } else {
        let (edges, read) = edges(
          self.dictionary,
          symbols,
          at,
          chunks[chunk],
          unfinished~,
          names=self.names,
        )
        let edges = edges.map(edge => self.prefer_left(edge))
        if at == 0 {
          let (edges, continuation_read) = self.prefer_continuation(
            symbols, edges,
          )
          (edges, @cmp.maximum(read, continuation_read))
        } else {
          (edges, read)
        }
      }
      self.columns.push({ paths, edges, read, })
    }
    let { paths, edges, .. } = self.columns[at]
    self.join(at, paths, edges, limits, reached)
  }
  let paths = reached[symbols.length()].paths().to_array()
  self.columns.push({ paths, edges: [], read: symbols.length() + 1, })
  connect(self.dictionary, paths.iter(), @dictionary.boundary, limit)
}

///|
/// 前回の途中結果のうち、記号列 `symbols` と、その区間 `chunks` で変わらない位置だけを残し、残した位置の数を返す。先頭の `same` 文字は前回と同じ。
fn Search::keep_unchanged(
  self : Search,
  symbols : Array[Char],
  chunks : Array[Chunk],
  same : Int32,
) -> Int32 {
  let mut start = unchanged(self.columns, same)
  if chunks
    .iter()
    .zip(self.chunks.iter())
    .find_first(pair => !pair.0.is_same(pair.1))
    is Some((chunk, _)) {
    start = @cmp.minimum(start, chunk.start)
  }
  // `is_identifier` は前後の記号を、`is_camel_case` は後ろの大文字を見るので、記号が変わった区間では、`read` では引き継げる位置が決まらない
  let mut changed = same
  while changed > 0 && symbols[changed - 1] != ' ' {
    changed -= 1
  }
  let depends_on_context = (symbols : Array[Char]) => {
    let symbols = symbols[changed:chunk_end(symbols, changed)]
    symbols.any(c => c is ('_' | ':' | '.' | '/')) ||
    @path.is_camel_case(symbols)
  }
  if depends_on_context(symbols) || depends_on_context(self.symbols) {
    start = @cmp.minimum(start, changed)
  }
  self.columns.truncate(start)
  let mut same_typos = same
  for pair in chunks.iter().zip(self.chunks.iter()) {
    let ((typos, english), (last_typos, last_english)) = (
      pair.0.typos_ends,
      pair.1.typos_ends,
    )
    for ends in [(typos, last_typos), (english, last_english)] {
      if ends.0 != ends.1 {
        same_typos = @cmp.minimum(same_typos, @cmp.minimum(ends.0, ends.1))
      }
    }
  }
  for columns in self.corrected {
    columns.truncate(@cmp.minimum(start, unchanged(columns, same_typos)))
  }
  start
}

///|
/// 先頭の `same` 文字だけが前回と同じときに、途中結果を引き継げる位置の数
fn unchanged(columns : Array[Column], same : Int32) -> Int32 {
  columns.search_by(column => column.read > same).unwrap_or(columns.length())
}

///|
/// 左文脈と同じ表記を優先する。
///
/// 対象は、文脈から表記が決まらない固有名詞と、かなで書くかどうかが書く人の好みになる語だけ。
/// 漢字の普通の語は、同音異義語 (`橋` と `箸`) を取り違えるので優先しない。
fn Search::prefer_left(self : Search, edge : Edge) -> Edge {
  let surface = edge.token.surface
  let is_same = edge.kind is Japanese &&
    (if self.dictionary.is_proper_noun(edge.token) {
      contains_name(self.left, surface)
    } else {
      surface.length() >= SAME_AS_LEFT_KANA &&
      surface.iter().all(c => c is ('ぁ'..<='ゖ' | 'ァ'..<='ヺ' | 'ー')) &&
      self.left.contains(surface)
    })
  guard is_same else { return edge }
  {
    ..edge,
    token: { ..edge.token, cost: edge.token.cost - SAME_AS_LEFT_COST, },
  }
}

///|
/// `text` に `name` があるか。1 文字の名前 (`原`) は、ほかの語 (`大原`・`原因`) の一部を除く。
fn contains_name(text : String, name : String) -> Bool {
  if name.length() > 1 {
    return text.contains(name)
  }
  let mut rest = text[:]
  while rest.split_once(name) is Some((before, after)) {
    if !before.iter().last().map_or(false, @english.is_kanji) &&
      !after.get_char(0).map_or(false, @english.is_kanji) {
      return true
    }
    rest = after
  }
  false
}

///|
/// 位置 `at` までの変換 `paths` に、そこから始まる語 `edges` をつなぎ、届いた位置の `reached` に足す。
/// 届いた位置の `limits` 以上のコストになる変換は捨てる。
///
/// 英字の隣の語の打ち間違いは、日本語の語も英単語も直さない。直すと、一覧に無い英単語の続きが消える (`GitHub の actions` の `s`)。
fn Search::join(
  self : Search,
  at : Int32,
  paths : Array[Path],
  edges : Array[Edge],
  limits : Array[Int32],
  reached : Array[Reached],
) -> Unit {
  let lowest = lowest_cost(paths)
  // 左品詞と、`Modified` の語かどうかごとの、連接コストを足した変換
  let joined : Map[(@dictionary.PartOfSpeech, Bool), Array[Path]] = Map([])
  for edge in edges {
    let { left, right, cost, surface, } = edge.token
    let is_modified = edge.kind is Modified
    let limit = limits[edge.end]
    if paths is [] || lowest + cost >= limit {
      continue
    }
    let before = if edge.kind is (English | Letter) {
      let paths = paths
        .iter()
        .map(path => {
          guard path.words is Word(previous, ..) else { path }
          let cost = if splits_english(self.symbols, at, previous, edge) {
            SPLIT_ENGLISH_COST
          } else if self.unfinished &&
            is_unfinished_kana(self.symbols, at, previous, edge) {
            UNFINISHED_KANA_COST
          } else {
            0
          }
          { ..path, cost: path.cost + cost, }
        })
      connect(self.dictionary, paths, left, PATHS_PER_PART)
    } else {
      joined.get_or_init((left, is_modified), () => {
        let paths = if is_modified {
          paths.iter().map(path => path.before_modified())
        } else {
          paths.iter()
        }
        connect(self.dictionary, paths, left, PATHS_PER_PART)
      })
    }
    let group = reached[edge.end].0.get_or_init(right, () => [])
    // 変換ごとに語を探すと遅いので、同じ打鍵が前に無い語を先に除く
    let may_repeat = surface.iter().any(@english.is_kanji) &&
      is_typed_before(self.symbols, at, edge.end)
    for path in before {
      let is_repeated = may_repeat && path.words.contains(edge.reading, surface)
      let cost = path.cost +
        cost -
        (if is_repeated { REPEATED_COST } else { 0 })
      if !may_repeat &&
        group.length() == PATHS_PER_PART &&
        cost >= group[PATHS_PER_PART - 1].cost {
        break
      }
      let is_beside_english = (
          edge.kind is (Corrected | CorrectedEnglish) &&
          is_letter(path.text.get_char(path.text.length() - 1))
        ) ||
        (
          path.words is Word({ kind: Corrected | CorrectedEnglish, .. }, ..) &&
          is_letter(surface.get_char(0))
        )
      if cost >= limit || is_beside_english {
        continue
      }
      insert(
        group,
        {
          cost,
          right,
          text: path.text + surface,
          words: Word(edge, previous=path.words),
          is_modified: path.is_modified || is_modified,
        },
        PATHS_PER_PART,
      )
    }
  }
}

///|
/// `previous` の後ろに、`at` から始まる `edge` をつなぐと、一覧に無い英単語の一部を一覧の英単語とみなすことになる (`dot` → dOT・`camel` → CAMEl) か。
/// 複数形の `s` (`APIs`) と、大文字で区切った語 (`mRNA`) は除く。
fn splits_english(
  symbols : ArrayView[Char],
  at : Int32,
  previous : Edge,
  edge : Edge,
) -> Bool {
  match (previous.kind, edge.kind) {
    (Letter, English) => !symbols[at].is_ascii_uppercase()
    (English, Letter) => symbols[at] != 's'
    (English, English) =>
      (previous.token.surface.length() <= 2 || edge.token.surface.length() <= 2) &&
      !symbols[at:edge.end].iter().all(c => c.is_ascii_uppercase())
    (Letter, Letter)
    | (Japanese | Modified | Corrected | CorrectedEnglish | Pending | Space, _)
    | (_, Japanese | Modified | Corrected | CorrectedEnglish | Pending | Space) =>
      false
  }
}

///|
/// 日本語に続く、区間の末尾の略語 `edge` が、打ちかけのローマ字とも読めるか (`友だch`・`これはts`)
fn is_unfinished_kana(
  symbols : ArrayView[Char],
  at : Int32,
  previous : Edge,
  edge : Edge,
) -> Bool {
  previous.kind is Japanese &&
  edge.kind is English &&
  symbols.get(edge.end) is (None | Some(' ')) &&
  @romaji.is_pending(symbols[:edge.end], at)
}

///|
/// `at` から `end` までの打鍵が、`at` より前にもあるか
fn is_typed_before(symbols : ArrayView[Char], at : Int32, end : Int32) -> Bool {
  let length = end - at
  for start in 0..<=(at - length) {
    if symbols[start:start + length] == symbols[at:end] {
      return true
    }
  }
  false
}
