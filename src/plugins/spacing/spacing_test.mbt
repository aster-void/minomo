///|
/// 変換結果が `text` になるエンジンを `plugins` で包んだときの、変換結果
fn postprocess(
  plugins : Array[&@plugins.Plugin],
  left : String,
  text : String,
  typed~ : String = "",
) -> String raise {
  let mut convert : @plugins.Convert = request => {
    symbols: request.symbols,
    candidates: @engine.Candidates::plain(text, []),
    suggestions: [],
    ends: [],
  }
  for plugin in plugins.rev() {
    let next = convert
    convert = request => plugin.on_convert(request, next~)
  }
  convert({ left, symbols: @plugins.typed_symbols(typed), purpose: Live, }).candidates.first.text
}

///|
fn check(cases : Array[(String, String, String)]) -> Unit raise {
  for case in cases {
    let (left, text, expected) = case
    let text = postprocess(
      [
        @spacing.SpaceUnits::{ },
        @spacing.SpaceParentheses::{ },
        @spacing.SpaceScripts::{ },
      ],
      left,
      text,
    )
    assert_eq(text, expected)
  }
}

///|
test "日本語と英数字の間" {
  check([
    ("", "これはAPIです", "これは API です"),
    ("", "2026年12月28日", "2026 年 12 月 28 日"),
    ("", "第5回、APIを「DB」へ", "第 5 回、API を「DB」へ"),
    ("", "3Dプリンター", "3D プリンター"),
    ("", "スキーv2", "スキー v2"),
    // 打鍵にスペースがあった場合
    ("", "API を", "API を"),
  ])
}

///|
test "左文脈との間" {
  check([
    ("API", "を使う", " を使う"),
    ("API ", "を使う", "を使う"),
    ("これは", "APIです", " API です"),
    ("これは", "API", " API"),
    ("これは", "", ""),
    ("重さは10", "kg", " kg"),
  ])
}

///|
test "打ちかけのローマ字の前には入れない" {
  check([
    ("", "良い点k", "良い点k"),
    ("", "今日sh", "今日sh"),
    ("今日", "k", "k"),
    ("", "今日はvim", "今日は vim"),
    ("", "今日はA", "今日は A"),
  ])
}

///|
test "笑いの w の前後には入れない" {
  check([
    ("", "草www", "草www"),
    ("", "草wwwそれで", "草wwwそれで"),
    ("", "きたw！", "きたw！"),
    ("草w", "wwそれ", "wwそれ"),
    ("", "wwwを見る", "www を見る"),
    ("", "今日はwww2を", "今日は www2 を"),
  ])
}

///|
test "数字と単位の間" {
  check([
    ("", "10kgの荷物", "10 kg の荷物"),
    ("", "1.5GB", "1.5 GB"),
    ("", "100MB/s", "100 MB/s"),
    ("", "10 kg", "10 kg"),
    ("", "50%", "50%"),
    ("", "4K", "4K"),
    ("", "iPhone5s", "iPhone5s"),
    ("", "1h30m", "1h30m"),
  ])
}

///|
test "括弧の外側" {
  check([
    ("", "助け(tasuke)です", "助け (tasuke) です"),
    ("", "GitHub(ギットハブ)は", "GitHub (ギットハブ) は"),
    ("助け", "(", " ("),
    ("(tasuke)", "です", " です"),
    ("", "foo(bar)", "foo(bar)"),
    ("", "助け (tasuke) です", "助け (tasuke) です"),
    ("", "(助け)、", "(助け)、"),
  ])
}
