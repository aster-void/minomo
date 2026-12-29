///|
/// `plugin` が、打鍵 `typed` から作ってエンジンに渡す記号列
fn preprocess(
  plugins : Array[&@plugins.Plugin],
  typed : String,
) -> String raise {
  @plugins.preprocess(plugins, typed).unwrap()
}

///|
fn latex(symbols : String) -> String raise {
  preprocess([@notation.Latex::new()], symbols)
}

///|
fn html(symbols : String) -> String raise {
  preprocess([@notation.Html::new()], symbols)
}

///|
test "LaTeX" {
  let cases = [
    ("a\\neqb", "a≠b"),
    ("\\alpha^2_{\\beta}", "α^2_{β}"),
    ("\\mathbb{R}", "ℝ"),
    ("\\mathbb{R", "\\mathbb{R"),
    ("\\not\\in", "∉"),
    ("\\quad", "\u{2003}"),
    // 最長の綴り
    ("\\inwotukau", "∈wotukau"),
    ("\\intwotukau", "∫wotukau"),
    ("\\intoha", "∈toha"),
    ("\\left(\\right)", "\\left(\\right)"),
    // 表に無いコマンド
    ("\\n\\frac{a}{b}\\begin", "\\n\\frac{a}{b}\\begin"),
    ("\\nniha", "\\nniha"),
    ("a\\", "a\\"),
  ]
  for case in cases {
    assert_eq(latex(case.0), case.1)
  }
}

///|
test "HTML" {
  let cases = [
    ("a&ne;b", "a≠b"),
    ("&#8800;&#x2260;&#X2260;", "≠≠≠"),
    ("&&Alpha;&alpha;", "&Αα"),
    ("&nbsp;", "\u{A0}"),
    ("&ne", "&ne"),
    ("a&b;c", "a&b;c"),
    // 文字にならない番号と、英数字・制御文字
    ("&#;&#x;&#xD800;&#x110000;", "&#;&#x;&#xD800;&#x110000;"),
    ("&#99999999999999999999;", "&#99999999999999999999;"),
    ("&#97;&#10;&#128;", "&#97;&#10;&#128;"),
  ]
  for case in cases {
    assert_eq(html(case.0), case.1)
  }
}
