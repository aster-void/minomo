///|
fn word(
  reading : String,
  cost : Int32,
  surface : String,
  left~ : Int32 = 1,
  right~ : Int32 = 1,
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
fn dictionary(words : Array[@dictionary.Word]) -> @dictionary.Dictionary raise {
  @dictionary.Dictionary::parse(
    @dictionary.build(
      {
        words,
        connections: { size: 9, costs: Array::make(81, 0), },
        parts: {
          "名詞,一般,*,*,*,*,*": PartOfSpeech(1),
          "名詞,固有名詞,一般,*,*,*,*": PartOfSpeech(2),
          "名詞,サ変接続,*,*,*,*,*": PartOfSpeech(3),
          "名詞,数,アラビア数字,*,*,*,*": PartOfSpeech(4),
          "記号,アルファベット,*,*,*,*,*": PartOfSpeech(5),
          "記号,一般,*,*,*,*,*": PartOfSpeech(6),
          "名詞,数,漢数字,*,*,*,*": PartOfSpeech(7),
          "名詞,接尾,助数詞,*,*,*,*": PartOfSpeech(8),
        },
        english: ["Zenn", "Rust", "open", "quizlet", "Zenn Pro"],
        common_english: [],
        names: [],
        phrases: [],
        lowercase_english: ["it", "is", "no", "op", "rust"],
        loanwords: [],
        excluded: [],
        dialect_parts: [],
      },
      symbols => symbols.replace(old="zl", new="→"),
    ),
  )
}

///|
test "search" {
  let dictionary = dictionary([
    word("ぜん", 5000, "善"),
    word("の", 10, "の"),
    word("こんにちは", 100, "こんにちは"),
    word("れんあい", 100, "恋愛"),
    word("れんない", 200, "連ない"),
    word("ど", 10, "度"),
    word("ぶん", 100, "文"),
    word("ぶん", 300, "分"),
  ])
  let texts = (symbols : String) => {
    Search::new(dictionary).run(symbols.to_array(), 2).map(p => p.text)
  }
  // 英単語と日本語の語を、同じコストで比べる
  assert_eq(texts("zennno"), ["Zennの", "善の"])
  assert_eq(texts("ZENNno")[0], "Zennの")
  assert_eq(texts("konnichiha")[0], "こんにちは")
  assert_eq(texts("rennai"), ["恋愛", "連ない"])
  // 小文字だけの語は、打鍵の大文字を残す
  assert_eq(texts("openno")[0], "openの")
  assert_eq(texts("Openno")[0], "Openの")
  assert_eq(texts("Qui→etno")[0], "quizletの")
  // 変数名の一部は、一覧の表記にしない
  assert_eq(texts("zenn_openno")[0], "zenn_openの")
  assert_eq(texts("nofoo_barno")[0], "のfoo_barの")
  // 大文字で始まる綴りは、一覧に無くても英字のまま残す
  assert_eq(texts("Fireshipno")[0], "Fireshipの")
  assert_eq(texts("nonoFireship")[0], "ののFireship")
  let readings = (symbols : String) => {
    Search::new(dictionary).run(symbols.to_array(), 2).map(p => p.reading())
  }
  let ends = (symbols : String) => {
    Search::new(dictionary).run(symbols.to_array(), 2)[0].ends()
  }
  assert_eq(ends("konnichiha"), [2, 3, 5, 8, 10])
  assert_eq(ends("openno"), [1, 2, 3, 4, 6])
  // 打ちかけのローマ字と、打っている途中の英単語
  assert_eq(texts("nok")[0], "のk")
  assert_eq(ends("nosh"), [2, 3, 4])
  assert_eq(texts("noqui")[0], "のqui")
  assert_eq(readings("zennno"), ["Zennの", "ぜんの"])
  assert_eq(readings("nonoFireship")[0], "ののFireship")
  assert_eq(readings("5do→k")[0], "5ど→k")
  // 同じ読みの語は、表記をそろえた変換を優先する
  assert_eq(texts("bunnnobunn"), ["文の文", "分の分"])
  // 辞書に無い文字も失わない
  assert_eq(texts("5do→k")[0], "5度→k")
  assert_eq(texts("ぬ")[0], "ぬ")
  assert_eq(texts("漢")[0], "漢")
}

///|
test "途中結果を引き継いでも、最初から探索した結果と一致する" {
  let dictionary = dictionary([
    word("ぜん", 5000, "善"),
    word("の", 10, "の"),
    word("こんにちは", 100, "こんにちは"),
    word("れんあい", 100, "恋愛"),
    word("れんない", 200, "連ない"),
    word("れん", 50, "連", left=2, right=3),
    word("きって", 100, "切手", right=2),
    word("き", 90, "木", left=2),
    word("って", 30, "って", left=3),
  ])
  let search = Search::new(dictionary)
  let check = (symbols : String) => {
    let show = (paths : Array[Path]) => {
      paths.map(p => (p.cost, p.text, p.reading(), p.ends()))
    }
    let symbols = symbols.to_array()
    for unfinished in [true, false] {
      let convert = (search : Search) => {
        let typed = search.run(symbols, 4, unfinished~)
        (show(typed), show(search.correct(typed, 4, typos=2)))
      }
      assert_eq(convert(search), convert(Search::new(dictionary)))
    }
  }
  for
    line in [
      "konnichihazennno", "rennainokitte", "OpennoFireshipkitte", "zennoxtsuno-n'a",
      "Qui→etno5kittenn", "noquinoshitk", "kittenokitteno", "nozenn_openno", "konnnitihhanorennaikitteww",
      "nooepnnozemnkitte", "nov3noxutf8kittexnono", "zenn prono zenn kitte", "rust kitteno rust is no",
      "kitte zennpro openn kitteww", "foo_bar zenn/kitte rustno", "nozenn pronokitemkitte",
      "nopreopennno", "opensunoopensno", "nois-rust-openkittepre-", "pre-open zenn is",
      "きつてのkitteきつてきつて", "せんのきつて せん",
    ] {
    let symbols = line.to_array()
    for end in 1..<=symbols.length() {
      check(String::from_array(symbols[:end]))
    }
    for end in symbols.length()>..1 {
      check(String::from_array(symbols[:end]))
    }
    // 途中の記号の変更
    check(line)
    for at in 0..<symbols.length() {
      let changed = symbols.copy()
      changed[at] = 'n'
      check(String::from_array(changed))
      check(line)
    }
  }
}

///|
test "打ち間違いを直す" {
  let dictionary = dictionary([
    word("こんにちは", 100, "こんにちは"),
    word("よ", 10, "よ"),
    word("かいぜん", 100, "改善"),
    word("あん", 100, "案"),
  ])
  let search = Search::new(dictionary)
  let correct = (symbols : String, typos : Int32) => {
    let typed = search.run(symbols.to_array(), 8, unfinished=false)
    search.correct(typed, 1, typos~)
  }
  let corrected = (symbols, typos) => correct(symbols, typos).map(p => p.text)
  let cases = [
    // 余計な字・抜け・別の字・入れ替わり
    ("konnnitihha", ["こんにちは"]),
    ("konnnitha", ["こんにちは"]),
    ("konnnirtiha", ["こんにちは"]),
    ("konnniriha", ["こんにちは"]),
    ("konnnitiahyo", ["こんにちはよ"]),
    ("kaizenan", ["改善案"]),
    // 正しい打鍵・数字の直後・記号は直さない
    ("konnnitihayo", []),
    ("5yyo", []),
    ("5kmyo", []),
    ("[yo", []),
    // 数字の前の子音と、記号に挟まれた 1 文字
    ("yo5yov3", []),
    ("p・yo", []),
    // 英字の隣は直さない
    ("opensyo", []),
  ]
  for case in cases {
    let (symbols, expected) = case
    assert_eq((symbols, corrected(symbols, 1)), (symbols, expected))
  }
  assert_eq(correct("konnnitihhayo", 1)[0].ends(), [2, 4, 6, 8, 11, 13])
  // 直す数の上限
  assert_eq(corrected("konnnirihakpnnnitiha", 1), [
    "こんにりはこんにちは",
  ])
  assert_eq(corrected("konnnirihakpnnnitiha", 2), [
    "こんにちはこんにちは",
  ])
}

///|
test "濁点・半濁点・小書きの付け忘れを補う" {
  let dictionary = dictionary([
    word("がっこう", 100, "学校"),
    word("かつ", 4000, "勝つ"),
    word("がっ", 100, "ガッ"),
    word("ぱん", 100, "パン"),
  ])
  let search = Search::new(dictionary)
  let convert = (symbols : String) => {
    let path = search.run(symbols.to_array(), 1)[0]
    (path.text, path.cost, path.ends())
  }
  assert_eq(convert("がつこう"), ("学校", 4100, [1, 2, 3, 4]))
  assert_eq(convert("はん"), ("パン", 4100, [1, 2]))
  assert_eq(convert("ばん"), ("パン", 4100, [1, 2]))
  // 押し忘れが何か所あっても、`FIRST_MODIFIED_COST` は 1 度だけ足す
  assert_eq(
    convert("かつこうはん"),
    ("学校パン", 6200, [1, 2, 3, 4, 5, 6]),
  )
  // 打鍵のとおりの語が低コストなら、補わない
  assert_eq(convert("かつ"), ("勝つ", 4000, [1, 2]))
  assert_eq(convert("ぱん"), ("パン", 100, [1, 2]))
}

///|
test "英単語の打ち間違いを直す" {
  let dictionary = dictionary([word("の", 10, "の"), word("か", 10, "か")])
  let search = Search::new(dictionary)
  let corrected = (symbols : String, unfinished : Bool) => {
    let symbols = symbols.to_array()
    let typed = search.run(symbols, 8, unfinished~)
    search.correct(typed, 1, typos=1).map(path => (path.text, path.ends()))
  }
  let cases = [
    // 余計な字・抜け・別の字・入れ替わり
    ("opernkano", [("openかの", [1, 2, 3, 4, 5, 7, 9])]),
    ("noopnkano", [("のopenかの", [2, 3, 4, 5, 7, 9])]),
    ("oprnkano", [("openかの", [1, 2, 3, 4, 6, 8])]),
    ("oepnkano", [("openかの", [1, 2, 3, 4, 6, 8])]),
  ]
  for case in cases {
    let (symbols, expected) = case
    assert_eq((symbols, corrected(symbols, true)), (symbols, expected))
  }
  let becomes_open = (symbols, unfinished) => {
    corrected(symbols, unfinished).any(path => path.0.contains("open"))
  }
  // 正しい打鍵・複数形・大文字や数字を含む綴りは直さない
  for
    symbols in [
      "openkano", "openskano", "Oepnkano", "oepn5kano", "5oepnkano", "oepn_nokano",
    ] {
    assert_eq((symbols, becomes_open(symbols, true)), (symbols, false))
  }
  // 続きを打つと別の語になる綴りは、変換キーを押してから直す。英単語に続く打ちかけのかなは残す
  assert_false(becomes_open("oepn", true))
  assert_true(becomes_open("oepn", false))
  assert_false(becomes_open("openk", false))
  // 辞書の表記にしない設定
  let search = Search::new(dictionary, names=false)
  let typed = search.run("zennmka".to_array(), 8, unfinished=false)
  assert_eq(search.correct(typed, 1, typos=1).map(p => p.text), ["zennか"])
}

///|
test "typos_end" {
  let cases = [
    ("sorega", 4, 6),
    ("soreg", 2, 4),
    ("sorega。", 7, 7),
    ("soredaww", 4, 6),
    ("k", 0, 0),
    ("a", 0, 0),
    ("ka", 0, 2),
  ]
  for case in cases {
    let (symbols, unfinished, finished) = case
    let end = unfinished => typos_end(symbols.to_array(), unfinished~)
    assert_eq((symbols, end(true), end(false)), (symbols, unfinished, finished))
  }
}

///|
test "左文脈と表記を揃える" {
  let dictionary = dictionary([
    word("はら", 100, "腹"),
    word("はら", 600, "原", left=2, right=2),
    word("たしか", 100, "確か"),
    word("たしか", 600, "たしか"),
    word("はし", 100, "箸"),
    word("はし", 600, "橋"),
  ])
  let search = Search::new(dictionary)
  let convert = (left : String, symbols : String) => {
    search.run(symbols.to_array(), 1, left~)[0].text
  }
  assert_eq(convert("", "hara"), "腹")
  assert_eq(convert("原さん。", "hara"), "原")
  // `大原`・`原因` の `原` は、名前でない
  assert_eq(convert("大原さんの原因。", "hara"), "腹")
  assert_eq(convert("たしかに。", "tasika"), "たしか")
  assert_eq(convert("", "tasika"), "確か")
  assert_eq(convert("橋。", "hasi"), "箸")
}

///|
test "1 か所だけを替えた変換" {
  let dictionary = dictionary([
    word("れんあい", 100, "恋愛"),
    word("の", 10, "の"),
    word("ぶん", 100, "文"),
    word("ぶん", 300, "分"),
    word("んお", 100, "んお"),
  ])
  let search = Search::new(dictionary)
  let variants = (symbols : String, limit : Int32) => {
    let path = search.run(symbols.to_array(), 1, unfinished=false)[0]
    search
    .variants(path, [], limit)
    .map(v => (v.path.text, v.part.text, v.original.text))
  }
  // コストの低い順。比べるのは、替えた所の次の語まで
  assert_eq(variants("rennainobunnno", 1), [
    ("恋愛の分の", "恋愛の分の", "恋愛の文の"),
  ])
  assert_eq(variants("bunnnorennaino", 100).iter().take(1).to_array(), [
    ("分の恋愛の", "分の", "文の"),
  ])
  let texts = variants("rennaino", 100).map(v => v.0)
  for text in ["れんあいの", "レンアイの", "rennaiの"] {
    assert_true(texts.contains(text))
  }
  // ら行五段活用の動詞は、語幹だけをカタカナにする
  assert_true(variants("bunntteno", 1000).any(v => v.0 == "ブンっての"))
  // 一覧に無い英単語は、語の区切りと違っても打鍵のままにする
  for
    case in [
      ("httpdnobunn", "httpdの文"),
      ("xnobunn", "xの文"),
      ("gtk-xnobunn", "gtk-xの文"),
    ] {
    let (symbols, expected) = case
    assert_eq(
      (symbols, variants(symbols, 1000).any(v => v.0 == expected)),
      (symbols, true),
    )
  }
  assert_eq(variants("rennai", 100), [])
}

///|
test "一覧に無い英単語とみなせる綴り" {
  let dictionary = dictionary([])
  let texts = (symbols : String) => {
    let symbols = symbols.to_array()
    literals(dictionary, symbols, 0, symbols.length()).map(e => e.token.surface)
  }
  let cases = [
    ("httpdni", ["h", "htt", "http", "httpd", "httpdni"]),
    (
      "css2xyzwo",
      ["c", "css", "css2", "css2x", "css2xy", "css2xyz", "css2xyzwo"],
    ),
    ("gtk-xni", ["g", "gt", "gtk", "gtk-x", "gtk-xni"]),
    // かなの綴りの途中では区切らない
    ("kattakita", []),
    ("konnnitiha", []),
    // `xn` は、母音の前では ん とみなさない
    ("xni", ["x"]),
  ]
  for case in cases {
    let (symbols, expected) = case
    assert_eq((symbols, texts(symbols)), (symbols, expected))
  }
}

///|
test "綴りから英単語とわかる語" {
  let dictionary = dictionary([
    word("の", 10, "の"),
    word("だ", 10, "だ"),
    word("よう", 100, "用"),
    word("を", 10, "を"),
    word("ほん", 100, "本"),
  ])
  let convert = (symbols : String) => {
    Search::new(dictionary).run(symbols.to_array(), 1)[0].text
  }
  let cases = [
    // 数字の前の綴り
    ("nov3noutf8dano", "のv3のutf8だの"),
    // 後ろの長い日本語まで 1 語にしない
    ("Tarswonohonnyouno", "Tarsをの本用の"),
  ]
  for case in cases {
    assert_eq((case.0, convert(case.0)), case)
  }
}

///|
test "拡張子か TLD の付いた名前" {
  let dictionary = dictionary([
    word("を", 10, "を"),
    word("ふぉ", 6000, "フォ"),
    word("ひらく", 100, "開く"),
  ])
  let search = Search::new(dictionary)
  for name in ["foo.js", "src/app.ts", "example.com"] {
    let typed = "\{name}wohiraku"
    // 1 文字ずつ打っても、名前は変わらない
    for end in (name.length() - 1)..<=typed.length() {
      let text = search.run(typed[:end].to_array(), 1)[0].text
      let shown = @cmp.minimum(end, name.length())
      assert_eq(
        (typed[:end].to_owned(), text[:shown].to_owned()),
        (typed[:end].to_owned(), typed[:shown].to_owned()),
      )
    }
    assert_eq(search.run(typed.to_array(), 1)[0].text, "\{name}を開く")
  }
}

///|
test "2 か所を替えた候補" {
  // 隣り合う 2 か所は、互いの点に影響するので合わせない
  assert_eq(
    pairs("今日は雨だ", [
      (-1, "京は雨だ"),
      (-2, "今日は飴だ"),
      (-4, "今日わ雨だ"),
      (-8, "今日は雨駄"),
    ]),
    [(-3, "京は飴だ"), (-9, "京は雨駄"), (-12, "今日わ雨駄")],
  )
}

///|
test "2 つの変換の違う所" {
  let dictionary = dictionary([
    word("の", 10, "の"),
    word("ぶん", 100, "文"),
    word("ぶん", 300, "分"),
    word("ぜん", 5000, "善"),
  ])
  let differences = (symbols : String) => {
    let paths = Search::new(dictionary).run(symbols.to_array(), 2)
    let words = paths.map(path => path.words.to_array())
    Difference::between(words[0], words[1], word => word.token.surface).map(d => {
      (d.before, d.reading, d.texts)
    })
  }
  assert_eq(differences("nobunno"), Some(("の", "ぶん", ("文", "分"))))
  // 英単語を含む違いは比べない
  assert_eq(differences("nozennno"), None)
}

///|
test "`=` を含む語" {
  let dictionary = dictionary([
    word("み", 100, "身"),
    word("ご", 100, "語"),
    word("み=ご", 100, "ミ＝ゴ"),
  ])
  let convert = (symbols : String) => {
    Search::new(dictionary).run(symbols.to_array(), 1)[0].text
  }
  assert_eq(convert("mi=go"), "ミ＝ゴ")
  assert_eq(convert("go=mi"), "語=身")
}

///|
test "空白を含む記号列" {
  let dictionary = dictionary([
    word("の", 10, "の"),
    word("ぷろの", 100, "プロの"),
    word("いて", 100, "居て"),
  ])
  let search = Search::new(dictionary)
  let texts = (symbols : String) => {
    search.run(symbols.to_array(), 4, unfinished=false).map(p => p.text)
  }
  let cases = [
    // 空白を含む見出しの語。空白を省いて打ってもよい
    ("zenn pro", "Zenn Pro"),
    ("zenn prono", "Zenn Proの"),
    ("zennprono", "Zenn Proの"),
    ("nozenn prono", "のZenn Proの"),
    // 大文字で打った語は、打鍵のまま
    ("ZENN pro", "ZENN Pro"),
    ("ZENN is", "ZENN is"),
    // 英単語だけの区間は、日本語にしない
    ("no it is", "no it is"),
    ("it's no", "it's no"),
    ("isn't it", "isn't it"),
    ("I'm no", "I'm no"),
    // 普通の英単語でもある名前は、英語の文の中では打鍵のまま
    ("zenn is", "Zenn is"),
    ("rust is", "rust is"),
    ("it rust", "it rust"),
    ("rust no", "rust no"),
    ("rust -> zenn", "Rust -> Zenn"),
    ("rust openの", "Rust openの"),
    ("rust ", "Rust "),
    // 綴りの一部は、一覧の表記にしない
    ("zenn-open it", "zenn-open it"),
    ("/zenn it", "/zenn it"),
    ("(zenn) it", "(Zenn) it"),
    ("  の ", "  の "),
  ]
  for case in cases {
    let (symbols, expected) = case
    assert_eq((symbols, texts(symbols)[0]), (symbols, expected))
  }
  // 優先しない表記も候補に残す
  assert_eq(texts("it rust"), ["it rust", "it Rust"])
  assert_eq(texts("zenn is"), ["Zenn is", "zenn is"])
}

///|
test "英語の文に続く記号列" {
  let dictionary = dictionary([
    word("の", 10, "の"),
    word("いて", 100, "居て"),
  ])
  let search = Search::new(dictionary)
  let text = (symbols : String, in_english : Bool) => {
    search.run(symbols.to_array(), 1, in_english~)[0].text
  }
  assert_eq(text("no", true), "no")
  // 途中結果を引き継がない
  assert_eq(text("no", false), "の")
  assert_eq(text("rust", false), "Rust")
  assert_eq(text("rust", true), "rust")
  assert_eq(text("ite", true), "居て")
}

///|
test "一覧の語から作った語" {
  let dictionary = dictionary([
    word("の", 10, "の"),
    word("ぷろの", 100, "プロの"),
    word("おぺんする", 5000, "おぺんする"),
  ])
  let text = (symbols : String) => {
    Search::new(dictionary).run(symbols.to_array(), 1)[0].text
  }
  assert_eq(text("preopenno"), "preopenの")
  assert_eq(text("opensno"), "opensの")
  assert_eq(text("pre-"), "pre-")
  assert_eq(text("is-rust-openno"), "is-rust-openの")
}

///|
test "`/` の解釈を決めるときに除く、打ちかけのローマ字" {
  let cases = [
    ("kyou/asit", 1),
    ("kyou/ash", 2),
    ("kyou/asita", 0),
    ("kyou/an", 0),
    ("src/test", 0),
    ("kyou/", 0),
  ]
  for case in cases {
    assert_eq((case.0, unsettled(case.0.to_array())), case)
  }
}

///|
test "打ちかけの英単語を補う" {
  let dictionary = dictionary([
    word("の", 10, "の"),
    word("おぺ", 100, "オペ"),
  ])
  let texts = (symbols : String) => {
    let search = Search::new(dictionary)
    search.completions(search.run(symbols.to_array(), 1)[0])
  }
  assert_eq(texts("noZen"), ["のZenn", "のZenn Pro"])
  assert_eq(texts("qui→"), ["quizlet"])
  // 日本語・短い綴り・打ち終えた語・パスの一部
  assert_eq(texts("zen"), [])
  assert_eq(texts("Op"), [])
  assert_eq(texts("rust"), [])
  assert_eq(texts("foo_rus"), [])
  // 打鍵の大文字
  assert_eq(texts("Ope"), ["Open"])
  assert_eq(texts("OPe"), [])
}

///|
test "左文脈の英単語の続き" {
  let dictionary = dictionary([
    word("の", 10, "の"),
    word("で", 10, "で"),
    word("えん", 10, "円"),
    word("ぺん", 10, "ペン"),
  ])
  let run = (left : String, symbols : String) => {
    let search = Search::new(dictionary)
    let best = search.run(symbols.to_array(), 1, left~)[0]
    (best.text, search.completions(best))
  }
  // 続きを打ち終えた綴りは、打鍵のままを 1 位にする
  assert_eq(run("これはRu", "st"), ("st", ["st"]))
  assert_eq(run("Ru", "stno").0, "stの")
  // 打ち終えた語に続くかな
  assert_eq(run("Rust", "no"), ("の", []))
  // かなとして読める綴りは、1 位を変えない
  assert_eq(run("o", "pen"), ("ペン", ["pen"]))
  assert_eq(run("op", "en"), ("円", ["en"]))
  // 続きを補う
  assert_eq(run("Ze", "n").1, ["nn", "nn Pro"])
  assert_eq(run("ZE", "n").1, ["nn", "nn Pro"])
  // 打ち終えた語に続くかなは補わない
  assert_eq(run("o", "pe").1, ["pen"])
  assert_eq(run("op", "e").1, [])
  // 空白と日本語の後は、続きではない
  assert_eq(run("op ", "en").1, [])
  assert_eq(run("opの", "en").1, [])
}

///|
test "左文脈の英単語の続きの終わり" {
  let dictionary = dictionary([])
  let ends = (head : String, symbols : String) => {
    continued_ends(dictionary, head.to_array(), symbols.to_array()).ends
  }
  assert_eq(ends("ru", "stno"), [2])
  assert_eq(ends("", "rust"), [])
  // かなの綴りの途中
  assert_eq(ends("ru", "sta"), [])
  assert_eq(ends("r", "ustta"), [3])
  assert_eq(ends("ope", "no"), [])
}
