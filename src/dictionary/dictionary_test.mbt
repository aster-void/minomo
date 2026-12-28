///|
fn build(sources : @dictionary.Sources) -> Bytes raise {
  @dictionary.build(sources, symbols => symbols.replace(old=".", new="。"))
}

///|
fn sources(words : Array[String]) -> @dictionary.Sources {
  {
    words: [words.join("\n")],
    connections: "7\n\{Array::makei(49, i => "\{i * 10}").join("\n")}\n",
    parts: (
      #|0 BOS/EOS,*,*,*,*,*,*
      #|1 名詞,一般,*,*,*,*,*
      #|2 名詞,固有名詞,一般,*,*,*,*
      #|3 名詞,サ変接続,*,*,*,*,*
      #|4 名詞,数,アラビア数字,*,*,*,*
      #|5 記号,アルファベット,*,*,*,*,*
      #|6 記号,一般,*,*,*,*,*
    ),
    english: ["GitHub\n", "Node.js\n"],
    excluded: "# 注釈\nぜん\t前\n",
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
        "かんじ\t1\t2\t300\t漢字", "かん\t1\t1\t200\t缶", "ぜん\t1\t1\t1\t前",
        "ぜん\t1\t1\t5\t善", "かんじ\t1\t1\t100\t感じ", "A\t1\t1\t1\tA",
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
  assert_eq(dictionary.connection(PartOfSpeech(2), PartOfSpeech(3)), 170)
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
  let bytes = build(sources(["かん\t1\t1\t200\t缶"]))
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
