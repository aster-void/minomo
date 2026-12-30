///|
/// 助数詞のコストを下げる量の、最大と刻み。刻みを細かくすると、左品詞の種類が増え、探索で連接コストを足す回数が増える。
const COUNTER_BONUS : Int32 = 1500

///|
const COUNTER_BONUS_STEP : Int32 = 100

///|
/// 助数詞のコストを決めるのに必要な、数詞の付いた語 (`一限`・`三限`) の数
const COUNTED_WORDS : Int32 = 3

///|
/// 読みの変わった助数詞を、合わない数詞につなぐコスト。`にぼん` と打つ人もいるので、禁止はしない。
const EUPHONY_COST : Int32 = 3000

///|
/// 助数詞の先頭の音
#derive(Eq)
priv enum Onset {
  /// 前の数で変わらない音か、変わる前の音
  Plain
  /// 連濁 (`さんぼん`)
  Voiced
  /// 半濁音 (`いっぽん`)
  SemiVoiced
}

///|
/// 数詞の末尾の音
#derive(Eq)
priv enum Tail {
  /// 助数詞の先頭の音を変えない音
  Other
  /// 連濁と半濁音にする `ん` (`三`・`千`・`万`・`何`)
  Nasal
  /// 半濁音だけにする `っ` と `よん` (`いっぽん`・`よんぷん`)
  Stop
}

///|
fn Tail::of(reading : String) -> Tail {
  if reading.has_suffix("っ") || reading.has_suffix("よん") {
    Stop
  } else if reading.has_suffix("ん") {
    Nasal
  } else {
    Other
  }
}

///|
fn Tail::accepts(self : Tail, onset : Onset) -> Bool {
  match (onset, self) {
    (Plain, _) | (Voiced, Nasal) | (SemiVoiced, Nasal | Stop) => true
    (Voiced, Other | Stop) | (SemiVoiced, Other) => false
  }
}

///|
/// 分数の `三分` の `分`。連濁ではなく、`十分` (じゅうぶん) を 10 分にしないように、算用数字にもしない。
const FRACTION : String = "ぶん"

///|
fn is_kanji_digit(c : Char) -> Bool {
  "〇一二三四五六七八九十百千万億兆".contains_char(c)
}

///|
/// 助数詞の先頭の音。読みの変わる前の助数詞が `counters` に無ければ、もとから濁音の助数詞 (`倍`・`番`) とみなす。
fn Onset::of(
  reading : String,
  surface : String,
  counters : Map[(String, String), Token],
) -> Onset {
  // `羽` の `わ` は、`ば`・`ぱ` に変わる
  let (onset, offset, others) = match reading.iter().head() {
    Some('ば') => (Voiced, 1, ["わ"])
    Some('ぱ') => (SemiVoiced, 2, ["わ"])
    Some('び' | 'ぶ' | 'べ' | 'ぼ') => (Voiced, 1, [])
    Some('ぴ' | 'ぷ' | 'ぺ' | 'ぽ') => (SemiVoiced, 2, [])
    Some(c) if "がぎぐげござじずぜぞだぢづでど".contains_char(c) =>
      (Voiced, 1, [])
    _ => return Plain
  }
  if reading == FRACTION {
    return Plain
  }
  let unvoiced = (reading[0].to_int() - offset).unsafe_to_char().to_string()
  let rest = reading[1:]
  if [unvoiced, ..others]
    .iter()
    .any(first => counters.contains(("\{first}\{rest}", surface))) {
    onset
  } else {
    Plain
  }
}

///|
/// 助数詞の、数詞とのつながりを直す。
///
/// - Mozc には、数詞の付いた語がよく使う数にだけあり (`一限`・`三限`)、ほかの数 (`二限`) は助数詞のコストが高くて同音の語に負ける。
///   数詞の付いた語のコストから助数詞のコストを逆算し、数詞の後ろでだけ下げる。
/// - Mozc は、読みの変わった助数詞 (`軒` の `げん`) を、読みの変わらない数詞 (`二`) にもつなぐ。
///
/// 直した材料と、`Dictionary::numeral` で引く語を返す。
fn with_counters(sources : Sources) -> (Sources, Array[(Word, Numeral)]) {
  let ids = (prefix : String) => {
    Set::from_iter(
      sources.parts
      .iter()
      .filter(part => part.0.has_prefix(prefix))
      .map(part => part.1),
    )
  }
  let numbers = ids("名詞,数,漢数字,")
  let counters = ids("名詞,接尾,助数詞,")
  let prefixes = ids("接頭詞,数接続,")
  let digits = ids("名詞,数,アラビア数字,")
  let { size, costs, } = sources.connections
  let connection = (left : PartOfSpeech, right : PartOfSpeech) => {
    costs[left.0 * size + right.0]
  }
  // 読みと表記ごとの、最小のコストの語
  let number_words : Map[(String, String), Token] = Map([])
  let counter_words : Map[(String, String), Token] = Map([])
  for word in sources.words {
    let { reading, token, } = word
    let words = if counters.contains(token.left) {
      counter_words
    } else if numbers.contains(token.left) && numbers.contains(token.right) {
      number_words
    } else {
      continue
    }
    let key = (reading, token.surface)
    if words.get(key).map_or(true, other => token.cost < other.cost) {
      words[key] = token
    }
  }
  // 数詞の付いた語のコストと、数詞と助数詞に分けたコストの差
  let differences : Map[(String, String), Array[Int32]] = Map([])
  let numerals = []
  for word in sources.words {
    let { reading, token, } = word
    if counters.contains(token.left) {
      if reading != FRACTION {
        numerals.push((word, Counter))
      }
      continue
    }
    if numbers.contains(token.left) && numbers.contains(token.right) {
      numerals.push((word, Number))
      continue
    }
    guard token.surface.get_char(0) is Some(c) && is_kanji_digit(c) else {
      continue
    }
    for i in 1..<reading.length() {
      for j in 1..<token.surface.length() {
        let key = (reading[i:].to_owned(), token.surface[j:].to_owned())
        guard counter_words.get(key) is Some(counter) &&
          number_words.get(
            (reading[:i].to_owned(), token.surface[:j].to_owned()),
          )
          is Some(number) else {
          continue
        }
        if key.0 != FRACTION {
          numerals.push((word, Counted))
        }
        // `百`・`万` は連接コストが低く、単位の大きい語 (`十万元`) ばかりの助数詞のコストが下がりすぎる
        guard numbers.contains(token.left) &&
          counter.right == token.right &&
          "一二三四五六七八九".contains(token.surface[:j]) else {
          continue
        }
        let split = connection(boundary, number.left) +
          number.cost +
          connection(number.right, counter.left) +
          counter.cost
        let whole = connection(boundary, token.left) + token.cost
        differences.get_or_init(key, () => []).push(split - whole)
      }
    }
  }
  // 増やした左品詞の、元の左品詞・下げる量・先頭の音
  let lefts : Array[(PartOfSpeech, Int32, Onset)] = []
  // 増やした右品詞の、元の右品詞・末尾の音
  let rights : Array[(PartOfSpeech, Tail)] = []
  let words = sources.words.map(word => {
    let { reading, token, } = word
    if counters.contains(token.left) {
      let key = (reading, token.surface)
      let bonus = match differences.get(key) {
        Some(values) if values.length() >= COUNTED_WORDS => {
          values.sort()
          let median = values[values.length() / 2]
          let bonus = (median + COUNTER_BONUS_STEP / 2) /
            COUNTER_BONUS_STEP *
            COUNTER_BONUS_STEP
          bonus.clamp(min=0, max=@cmp.minimum(COUNTER_BONUS, token.cost))
        }
        _ => 0
      }
      let onset = Onset::of(reading, token.surface, counter_words)
      if bonus == 0 && onset is Plain {
        return word
      }
      let part = (token.left, bonus, onset)
      let at = lefts
        .search(part)
        .unwrap_or_else(() => {
          lefts.push(part)
          lefts.length() - 1
        })
      let left = PartOfSpeech(size + at)
      { ..word, token: { ..token, left, cost: token.cost - bonus, }, }
    } else if numbers.contains(token.right) || prefixes.contains(token.right) {
      let tail = Tail::of(reading)
      if tail is Other {
        return word
      }
      let part = (token.right, tail)
      let at = rights
        .search(part)
        .unwrap_or_else(() => {
          rights.push(part)
          rights.length() - 1
        })
      // 右品詞の番号は、左品詞の数が決まってから付ける
      { ..word, token: { ..token, right: PartOfSpeech(-1 - at), }, }
    } else {
      word
    }
  })
  let first_right = size + lefts.length()
  let words = words.map(word => {
    let right = word.token.right.0
    guard right < 0 else { return word }
    let right = PartOfSpeech(first_right - 1 - right)
    { ..word, token: { ..word.token, right, }, }
  })
  let new_size = first_right + rights.length()
  let extended = []
  for row in 0..<new_size {
    let (right, tail) = if row < size {
      (PartOfSpeech(row), Other)
    } else if row < first_right {
      // 左品詞にだけ使うので、参照されない
      (boundary, Other)
    } else {
      rights[row - first_right]
    }
    for left in 0..<size {
      extended.push(connection(right, PartOfSpeech(left)))
    }
    let has_reading = numbers.contains(right) || prefixes.contains(right)
    for part in lefts {
      let (left, bonus, onset) = part
      let mut cost = connection(right, left)
      if !has_reading && !digits.contains(right) {
        cost += bonus
      }
      if has_reading && !tail.accepts(onset) {
        cost += EUPHONY_COST
      }
      extended.push(cost)
    }
    // 右品詞にだけ使うので、参照されない
    for _ in rights {
      extended.push(0)
    }
  }
  let connections = Connections::{ size: new_size, costs: extended, }
  ({ ..sources, words, connections, }, numerals)
}
