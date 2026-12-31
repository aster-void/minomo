///|
/// エンジンに渡した左文脈と記号列・候補・区切り。変換結果は、記号列を `<>` で囲んだもの
fn convert(
  plugin : &@plugins.Plugin,
  typed : String,
  purpose~ : @plugins.Purpose = Live,
) -> (Array[(String, String)], Array[String], Array[Int32]) raise {
  let calls = []
  let { candidates: { first, rest, }, ends, .. } = plugin.on_convert(
    { left: "左", symbols: @plugins.typed_symbols(typed), purpose, },
    next=request => {
      let text = request.symbols.map(s => s.text).join("")
      calls.push((request.left, text))
      {
        symbols: request.symbols,
        candidates: @engine.Candidates::plain("<\{text}>", ["<\{text}2>"]),
        suggestions: [],
        // 2 文字ずつ区切る
        ends: Array::makei(text.char_length() / 2, i => i * 2 + 2),
      }
    },
  )
  (calls, [first, ..rest].map(c => c.text), ends)
}

///|
fn literal() -> &@plugins.Plugin {
  @literal_letters.LiteralLetters::new()
}

///|
test "英字だけの打鍵は、打鍵のままを 1 番目にし、変換結果をその後ろに残す" {
  assert_eq(
    convert(literal(), "kyou"),
    ([("左", "kyou")], ["kyou", "<kyou>", "<kyou2>"], [1, 2, 3, 4]),
  )
  assert_eq(convert(literal(), "kyou", purpose=Candidates).1, [
    "kyou", "<kyou>", "<kyou2>",
  ])
  assert_eq(convert(literal(), "kyou", purpose=Reading).1, ["kyou"])
}

///|
test "かなの区間は、前の区間の結果を左文脈にして変換する" {
  assert_eq(
    convert(literal(), "これappをか"),
    (
      [
        ("左", "これ"),
        ("左<これ>app", "をか"),
        ("左", "これappをか"),
      ],
      [
        "<これ>app<をか>", "<これappをか>", "<これ2>app<をか>", "<これ>app<をか2>",
        "<これappをか2>",
      ],
      [2, 3, 4, 5, 7],
    ),
  )
}

///|
test "続きを打つ間、前のかなの区間を変換し直さない" {
  let plugin = literal()
  ignore(convert(plugin, "これa"))
  assert_eq(convert(plugin, "これap").0, [("左", "これap")])
}

///|
test "区間の境目" {
  let cases = [
    ("a1, b!-'[c]", "a1, b!-'[c]"),
    ("10kg", "10kg"),
    (".env", ".env"),
    ("- [app]を", "<- >[app]<を>"),
    ("これは [app] を", "<これは >[app] <を>"),
    ("これは-10.app.これ", "<これは-10.>app.<これ>"),
    ("app、か", "app<、か>"),
    ("かaかb", "<か>a<か>b"),
    // 英字が無い
    ("1,-", "<1,->"),
    ("かな!", "<かな!>"),
  ]
  for case in cases {
    assert_eq((case.0, convert(literal(), case.0).1[0]), case)
  }
}

///|
/// 入力中に `raw` を打った状態で Space を押したときの、`core` に渡るコマンド
fn space(raw : String, composing~ : Bool = true) -> @core.Command raise {
  let mut received : @core.Command = Exit
  ignore(
    @plugins.Plugin::on_key(
      @literal_letters.insert_space,
      {
        press: { key: Space, modifiers: @key.no_modifiers, },
        command: Convert,
        left: "",
        right: "",
        raw: Some(raw),
        live: if composing {
          Some(() => raise @engine.EngineError("変換しない"))
        } else {
          None
        },
        selection: None,
        reading: raw => raw,
      },
      next=event => {
        received = event.command
        { state: Empty, handled: true, commit: None, error: None, }
      },
    ),
  )
  received
}

///|
test "英字の区間の後の Space は空白" {
  for raw in ["kyou", "a ", "a - ", "Hi,", "v2", "かなapp", "\\alpha a"] {
    assert_eq((raw, space(raw)), (raw, Insert(' ')))
  }
  for raw in ["かな", "aか", "1,", "\\alpha", "a \\alpha ", "か\\alpha"] {
    assert_eq((raw, space(raw)), (raw, Convert))
  }
  // 候補を選んでいる間は、次の候補を選ぶ
  assert_eq(space("kyou", composing=false), Convert)
}

///|
test "打鍵の全体が英字の区間なら、打鍵のままの候補を先頭に戻し、重複した候補を除く" {
  let first = (typed : String) => {
    let { candidates: { first, rest, }, .. } = @plugins.Plugin::on_convert(
      @literal_letters.TypedFirst::{ },
      { left: "", symbols: @plugins.typed_symbols(typed), purpose: Live, },
      next=request => {
        symbols: request.symbols,
        candidates: @engine.Candidates::plain("1", ["2", typed, "3", "1"]),
        suggestions: [],
        ends: [],
      },
    )
    [first, ..rest].map(c => c.text)
  }
  assert_eq(first("enka"), ["enka", "1", "2", "3"])
  for typed in ["かa", "\\sax"] {
    assert_eq(first(typed), ["1", "2", typed, "3"])
  }
}
