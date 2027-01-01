///|
fn build(sources : @dictionary.Sources) -> Bytes raise {
  @dictionary.build(sources, symbols => symbols.replace(old=".", new="。"))
}

///|
fn word(
  reading : String,
  left : Int32,
  right : Int32,
  cost : Int32,
  surface : String,
) -> @dictionary.Word {
  {
    reading,
    token: {
      left: PartOfSpeech(left),
      right: PartOfSpeech(right),
      cost,
      surface,
    },
  }
}

///|
fn sources(words : Array[@dictionary.Word]) -> @dictionary.Sources {
  {
    words,
    connections: { size: 7, costs: Array::makei(49, i => i * 10), },
    parts: {
      "名詞,一般,*,*,*,*,*": PartOfSpeech(1),
      "名詞,固有名詞,一般,*,*,*,*": PartOfSpeech(2),
      "名詞,サ変接続,*,*,*,*,*": PartOfSpeech(3),
      "名詞,数,アラビア数字,*,*,*,*": PartOfSpeech(4),
      "記号,アルファベット,*,*,*,*,*": PartOfSpeech(5),
      "記号,一般,*,*,*,*,*": PartOfSpeech(6),
    },
    english: ["GitHub", "Node.js", "pen", "server"],
    common_english: ["github", "citadel"],
    names: ["Citadel", "mpv"],
    phrases: ["Citadel Pro", "Go To"],
    lowercase_english: ["make", "pen", "server"],
    loanwords: [
      ("server", ["サーバ", "サーバー"]),
      ("citadel", ["シタデル"]),
      ("github", ["ギットハブ"]),
      ("pen", ["ペン"]),
      ("page", ["ページ"]),
    ],
    excluded: [("ぜん", "前")],
    dialect_parts: [],
    collocations: [],
  }
}

///|
fn surfaces(
  dictionary : @dictionary.Dictionary,
  prefix : @dictionary.Prefix?,
  key : String,
) -> Array[String] {
  let mut prefix = prefix
  for c in key {
    guard prefix is Some(p) else { return [] }
    prefix = dictionary.advance(p, c)
  }
  match prefix {
    Some(p) => dictionary.tokens(p).map(t => t.surface)
    None => []
  }
}

///|
test "build した辞書を引く" {
  let dictionary = @dictionary.Dictionary::parse(
    build(
      sources([
        word("かんじ", 1, 2, 300, "漢字"),
        word("かん", 1, 1, 200, "缶"),
        word("ぜん", 1, 1, 1, "前"),
        word("ぜん", 1, 1, 5, "善"),
        word("かんじ", 1, 1, 100, "感じ"),
        word("A", 1, 1, 1, "A"),
      ]),
    ),
  )
  let japanese = key => surfaces(dictionary, Some(dictionary.japanese()), key)
  let english = key => surfaces(dictionary, dictionary.english(), key)
  assert_eq(japanese("かんじ"), ["感じ", "漢字"])
  assert_eq(japanese("かん"), ["缶"])
  assert_eq(japanese("か"), [])
  assert_eq(japanese("かんじん"), [])
  assert_eq(japanese(""), [])
  assert_eq(japanese("ぜん"), ["善"])
  assert_eq(japanese("A"), [])
  assert_eq(japanese("github"), [])
  assert_eq(english("github"), ["GitHub", "GitHub", "GitHub"])
  // `.` は、エンジンに渡る前に `。` に置き換わっている
  assert_eq(english("node。js")[0], "Node.js")
  assert_eq(english("citadel"), ["citadel"])
  assert_eq(english("citadel pro")[0], "Citadel Pro")
  assert_eq(english("citadelpro")[0], "Citadel Pro")
  // ローマ字として読める綴りは、空白を省くと日本語の打鍵と区別できない
  assert_eq(english("go to")[0], "Go To")
  assert_eq(english("goto"), [])
  let common = key => surfaces(dictionary, dictionary.common_english(), key)
  assert_eq(common("make"), ["make"])
  // `english` に同じ表記がある
  assert_eq(common("pen"), [])
  assert_eq(dictionary.connection(PartOfSpeech(2), PartOfSpeech(3)), 170)
}

///|
test "英単語に対応するカタカナの語" {
  let dictionary = @dictionary.Dictionary::parse(
    build(
      sources([
        word("さーば", 1, 1, 5000, "サーバ"),
        word("さーばー", 1, 1, 4000, "サーバー"),
      ]),
    ),
  )
  assert_eq(dictionary.loanword("server"), Some("サーバー"))
  assert_eq(dictionary.loanword("citadel"), Some("シタデル"))
  assert_eq(dictionary.loanword("serve"), None)
  // 表記に大文字がある語・綴りがカタカナの語のローマ字でもある語・一覧に無い語
  for word in ["github", "pen", "page"] {
    assert_eq(dictionary.loanword(word), None)
  }
}

///|
test "コストが負の語は、連接コストを下げる" {
  let dictionary = @dictionary.Dictionary::parse(
    build(
      sources([
        word("ばい", 3, 2, -30, "ばい"),
        word("かん", 3, 2, 5, "缶"),
      ]),
    ),
  )
  let token = (key : String) => {
    dictionary.tokens(
      dictionary.advance_all(dictionary.japanese(), key.iter()).unwrap(),
    )[0]
  }
  let preferred = token("ばい")
  let plain = token("かん")
  assert_eq(preferred.cost, 0)
  assert_true(preferred.right == PartOfSpeech(2))
  let connection = (right, token : @dictionary.Token) => {
    dictionary.connection(PartOfSpeech(right), token.left)
  }
  assert_eq(connection(2, plain), 170)
  assert_eq(connection(2, preferred), 140)
  // 0 より下がらない
  assert_eq(connection(0, plain), 30)
  assert_eq(connection(0, preferred), 0)
}

///|
test "数詞の先頭への連接コストを下げる" {
  let sources = sources([])
  let parts = sources.parts.copy()
  parts["名詞,接尾,助数詞,*,*,*,*"] = PartOfSpeech(0)
  let connections = @dictionary.Connections::{
    size: 7,
    costs: Array::make(49, 2000),
  }
  let dictionary = @dictionary.Dictionary::parse(
    build({ ..sources, parts, connections, }),
  )
  let connection = (right, left) => {
    dictionary.connection(PartOfSpeech(right), PartOfSpeech(left))
  }
  assert_eq(connection(1, 4), 500)
  // 数詞・助数詞の後ろと、数詞以外の語
  assert_eq(connection(4, 4), 2000)
  assert_eq(connection(0, 4), 2000)
  assert_eq(connection(4, 1), 2000)
}

///|
/// 品詞 4 が漢数字、5 が助数詞の辞書
fn counted(words : Array[@dictionary.Word]) -> @dictionary.Dictionary raise {
  let sources = sources(words)
  let parts = sources.parts.copy()
  parts["名詞,数,漢数字,*,*,*,*"] = PartOfSpeech(4)
  parts["名詞,接尾,助数詞,*,*,*,*"] = PartOfSpeech(5)
  parts["名詞,数,アラビア数字,*,*,*,*"] = PartOfSpeech(6)
  let connections = @dictionary.Connections::{
    size: 7,
    costs: Array::make(49, 2000),
  }
  @dictionary.Dictionary::parse(build({ ..sources, parts, connections, }))
}

///|
/// `left` と `right` をつなぐコスト。右の語のコストを含む
fn joined(
  dictionary : @dictionary.Dictionary,
  left : String,
  right : String,
) -> Int32 {
  let token = (key : String) => {
    dictionary.tokens(
      dictionary.advance_all(dictionary.japanese(), key.iter()).unwrap(),
    )[0]
  }
  let right = token(right)
  dictionary.connection(token(left).right, right.left) + right.cost
}

///|
test "助数詞のコストを、数詞の付いた語から補う" {
  let words = [
    word("かん", 1, 1, 0, "缶"),
    word("いち", 4, 4, 1000, "一"),
    word("に", 4, 4, 1000, "二"),
    word("さん", 4, 4, 1000, "三"),
    word("よん", 4, 4, 1000, "四"),
    word("げん", 5, 5, 4000, "限"),
    // 数詞と助数詞に分けると 1000 + 2000 + 4000
    word("いちげん", 4, 5, 5500, "一限"),
    word("さんげん", 4, 5, 6120, "三限"),
  ]
  // 数の付いた語が少ない
  assert_eq(joined(counted(words), "に", "げん"), 6000)
  let dictionary = counted(
    [..words, word("よんげん", 4, 5, 6900, "四限")],
  )
  assert_eq(joined(dictionary, "に", "げん"), 5100)
  // 数詞以外の後ろでは変えない
  assert_eq(joined(dictionary, "かん", "げん"), 6000)
}

///|
test "読みの変わった助数詞は、合う数詞の後ろを優先する" {
  let dictionary = counted([
    word("に", 4, 4, 0, "二"),
    word("さん", 4, 4, 0, "三"),
    word("よん", 4, 4, 0, "四"),
    word("ろっ", 4, 4, 0, "六"),
    word("ほん", 5, 5, 0, "本"),
    word("ぼん", 5, 5, 0, "本"),
    word("ぽん", 5, 5, 0, "本"),
    word("わ", 5, 5, 0, "羽"),
    word("ば", 5, 5, 0, "羽"),
    word("ばん", 5, 5, 0, "番"),
  ])
  let is_plain = (number, counter) => {
    joined(dictionary, number, counter) == 2000
  }
  let numbers = (counter : String) => {
    ["に", "さん", "よん", "ろっ"].filter(n => is_plain(n, counter))
  }
  assert_eq(numbers("ぼん"), ["さん"])
  assert_eq(numbers("ぽん"), ["さん", "よん", "ろっ"])
  assert_eq(numbers("ば"), ["さん"])
  assert_eq(numbers("ほん"), ["に", "さん", "よん", "ろっ"])
  assert_eq(numbers("ばん"), ["に", "さん", "よん", "ろっ"])
}

///|
test "算用数字にできる語を引く" {
  let dictionary = counted([
    word("さん", 4, 4, 0, "三"),
    word("じゅう", 4, 4, 0, "十"),
    word("ほん", 5, 5, 0, "本"),
    word("ぼん", 5, 5, 0, "本"),
    word("ぶん", 5, 5, 0, "分"),
    word("さんぼん", 1, 1, 0, "三本"),
    word("さんぼん", 1, 1, 0, "参本"),
    word("じゅうぶん", 1, 1, 0, "十分"),
  ])
  let numeral = (reading, surface) => dictionary.numeral(reading, surface)
  assert_true(numeral("さん", "三") is Some(Number))
  assert_true(numeral("ぼん", "本") is Some(Counter))
  assert_true(numeral("さんぼん", "三本") is Some(Counted))
  assert_true(numeral("さんぼん", "参本") is None)
  // 分数の `分`
  assert_true(numeral("じゅうぶん", "十分") is None)
}

///|
test "同じ綴りの英単語を拒否する" {
  let rejected = try
    build({ ..sources([]), english: ["GitHub", "Github"], })
  catch {
    _ => true
  } noraise {
    _ => false
  }
  assert_true(rejected)
}

///|
test "途中で切れたファイルを拒否する" {
  let bytes = build(sources([word("かん", 1, 1, 200, "缶")]))
  for length in [0, 10, 40, bytes.length() - 1] {
    let rejected = try
      @dictionary.Dictionary::parse(bytes[:length].to_owned())
    catch {
      _ => true
    } noraise {
      _ => false
    }
    assert_true(rejected)
  }
}

///|
test "英単語かを判定する" {
  let dictionary = @dictionary.Dictionary::parse(build(sources([])))
  for word in ["github", "GitHub", "citadel", "make", "Make"] {
    assert_true(dictionary.is_english(word))
  }
  assert_false(dictionary.is_english("mak"))
  assert_false(dictionary.is_english("makes"))
}

///|
test "ほかの出典に無い名前を区別する" {
  let dictionary = @dictionary.Dictionary::parse(build(sources([])))
  assert_true(dictionary.is_english("mpv"))
  assert_true(dictionary.is_name("mpv"))
  assert_false(dictionary.is_name("citadel"))
}

///|
test "綴りの続きを補う" {
  let dictionary = @dictionary.Dictionary::parse(
    build({
      ..sources([]),
      english: ["production", "Prologue"],
      common_english: ["prod", "prove", "prover"],
      phrases: ["Pro Tools"],
    }),
  )
  let completions = (typed : String, max_cost : Int32) => {
    guard dictionary.english() is Some(root) &&
      dictionary.advance_all(root, typed.iter()) is Some(prefix) else {
      return []
    }
    dictionary.completions(prefix, 3, max_cost~)
  }
  let all = @int.MAX_VALUE
  // コストが同じなら短い順。空白を省いた見出し (`protools`) の語と重複しない
  assert_eq(completions("pro", all), ["Prologue", "Pro Tools", "production"])
  // 打ち終えた語より、コストの低い語だけを補う
  assert_eq(completions("prod", all), ["production"])
  assert_eq(completions("production", all), [])
  assert_eq(completions("prov", all), ["prove", "prover"])
  assert_eq(completions("prov", @dictionary.ENGLISH_COST), [])
}

///|
test "方言の品詞の連接コストは、標準語の品詞を上限にする" {
  // 左文脈の右品詞 1 から、左品詞 5 (方言) と 6 (標準語) への連接
  let costs = Array::make(49, 9000)
  costs[1 * 7 + 6] = 200
  costs[6 * 7 + 1] = 300
  let build = dialect_parts => {
    @dictionary.Dictionary::parse(
      @dictionary.build(
        { ..sources([]), connections: { size: 7, costs, }, dialect_parts, },
        symbols => symbols,
      ),
    )
  }
  let cost = (dictionary : @dictionary.Dictionary, right, left) => {
    dictionary.connection(PartOfSpeech(right), PartOfSpeech(left))
  }
  let before = build([])
  let after = build([(PartOfSpeech(5), PartOfSpeech(6))])
  assert_eq([cost(before, 1, 5), cost(before, 5, 1)], [9000, 9000])
  assert_eq([cost(after, 1, 5), cost(after, 5, 1)], [1200, 300])
  assert_eq(cost(after, 1, 6), 200)
}

///|
test "共起する語の組を、次の語の表記の先頭で引く" {
  let sources = {
    ..sources([word("あめ", 1, 1, 100, "雨"), word("ふ", 1, 1, 100, "降"), word("ふ", 1, 1, 200, "譜")]),
    collocations: [("あめ", "雨", "降", 3000), ("し", "紙", "書", 3000)],
  }
  let dictionary = @dictionary.Dictionary::parse(build(sources))
  assert_eq(dictionary.collocation("あめ", "雨", "降る"), 3000)
  assert_eq(dictionary.collocation("あめ", "雨", "降った"), 3000)
  assert_eq(dictionary.collocation("あめ", "雨", "譜"), 0)
  assert_eq(dictionary.collocation("かみ", "紙", "書く"), 0)
  assert_eq(dictionary.collocation("し", "紙", "書く"), 3000)
}
