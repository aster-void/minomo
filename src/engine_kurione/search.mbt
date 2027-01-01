///|
/// 各位置に残す、右品詞の種類の数。1 位だけを求めるなら 4〜8 で足りるが、zenz に渡す候補に正解を残すには足りない。
const BEAM : Int32 = 16

///|
/// 漢字を含む語が、前にある語と読みも表記も同じときに、1 語ごとに下げるコスト。`この文を、あの分を` より `この文を、あの文を` を優先する。
/// 同音異義語を並べた文 (`紙の本と髪の上`) もあるので、僅差のときだけ順位が変わる大きさにする。
const REPEATED_COST : Int32 = 800

///|
/// 右品詞ごとに残す変換の数。文末が `。` の文は最後の右品詞が 1 種類なので、`CANDIDATES` より少ないと、候補の数もこの数までに減る。
const PATHS_PER_PART : Int32 = CANDIDATES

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
  paths : Array[Path],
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
/// `paths` の後ろに、始まりの種類が `left` の語をつなぐ境界のコストを足す。つなげない変換は除く。
fn cross(
  paths : Array[Path],
  left : @lattice.Left,
  is_modified~ : Bool,
) -> Array[Path] {
  let crossed = []
  for path in paths {
    if @lattice.border_cost(path.last_right(), left) is Some(cost) {
      let path = if is_modified { path.before_modified() } else { path }
      crossed.push({ ..path, cost: path.cost + cost, })
    }
  }
  crossed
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
/// 位置 `start` までの変換 `from` に、`end` までの語をつなぐ。位置ごとの変換を返す。`end` のほかの位置の変換は、`Reached::prune` で絞ったもの。
/// `limits` は、位置ごとの、変換のコストの上限。`steps` は、位置と、そこまでの変換から、つなぐ変換と語の組を決める。
fn Lattice::sweep(
  self : Lattice,
  from : Path?,
  start : Int32,
  end : Int32,
  limits : (Int32) -> Int32,
  steps : (Int32, Array[Path]) -> Array[(Array[Path], Array[Edge])],
) -> Array[Array[Path]] {
  let reached = Reached::all(end)
  if from is Some(path) {
    reached[start].0[path.right] = [path]
  }
  let found = Array::makei(start, _ => [])
  for at in start..<end {
    let paths = reached[at].prune()
    found.push(paths)
    for step in steps(at, paths) {
      let (paths, edges) = step
      let edges = edges.filter(edge => edge.end <= end)
      self.join(at, paths, edges, limits, reached)
    }
  }
  found.push(reached[end].paths().to_array())
  found
}

///|
/// 打鍵のとおりの、位置ごとの変換。記号列が空でなければ、末尾の変換は必ず 1 個以上ある。
fn Lattice::typed(self : Lattice) -> Array[Array[Path]] {
  let limits = _ => @int.MAX_VALUE
  self.sweep(Some(empty), 0, self.symbols.length(), limits, (at, paths) => {
    [(paths, self.edges[at])]
  })
}

///|
/// 記号列の末尾までの変換 `paths` を、コストの低い順に最大 `limit` 個にする。
fn Lattice::best(
  self : Lattice,
  paths : Array[Path],
  limit : Int32,
) -> Array[Path] {
  connect(self.dictionary, paths, @dictionary.boundary, limit)
}

///|
/// 位置 `at` までの変換 `paths` に、そこから始まる語 `edges` をつなぎ、届いた位置の `reached` に足す。
/// 届いた位置の `limits` 以上のコストになる変換は捨てる。
fn Lattice::join(
  self : Lattice,
  at : Int32,
  paths : Array[Path],
  edges : Array[Edge],
  limits : (Int32) -> Int32,
  reached : Array[Reached],
) -> Unit {
  let lowest = lowest_cost(paths)
  // 始まりの種類と `Modified` の語かどうかごとの、境界のコストを足した変換
  let bordered : Map[(@lattice.Left, Bool), Array[Path]] = Map([])
  // さらに左品詞ごとの、連接コストを足した変換
  let joined : Map[(@dictionary.PartOfSpeech, @lattice.Left, Bool), Array[Path]] = Map([],
  )
  for edge in edges {
    let { left, right, cost, surface, } = edge.token
    let is_modified = edge.correction is Modified
    let limit = limits(edge.end)
    if paths is [] || lowest + cost >= limit {
      continue
    }
    let border = edge.left(self.symbols, at, unfinished=self.unfinished)
    let before = joined.get_or_init((left, border, is_modified), () => {
      let paths = bordered.get_or_init((border, is_modified), () => {
        cross(paths, border, is_modified~)
      })
      connect(self.dictionary, paths, left, PATHS_PER_PART)
    })
    let group = reached[edge.end].0.get_or_init(right, () => [])
    // 変換ごとに語を探すと遅いので、同じ打鍵が前に無い語を先に除く
    let may_repeat = surface.iter().any(@chars.is_kanji) &&
      is_typed_before(self.symbols, at, edge.end)
    for path in before {
      let is_repeated = may_repeat && path.words.contains(edge.reading, surface)
      let bonus = path.collocation_bonus(self.dictionary, surface)
      let cost = path.cost +
        cost -
        bonus -
        (if is_repeated { REPEATED_COST } else { 0 })
      if !may_repeat &&
        group.length() == PATHS_PER_PART &&
        cost >= group[PATHS_PER_PART - 1].cost {
        break
      }
      if cost >= limit {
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
