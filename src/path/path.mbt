///|
/// パスか URL の一部なので、日本語の記号に置き換えない文字か。
/// `/` と `.` `~` `:` が隣り合えば (`./..`・`~/`・`https://`)、そこから次の `,` か空白までをパスとみなす。
/// パスの中でも、後ろに英数字が続かない `.` `?` などは、文の記号とみなす。
/// 拡張子かドメインで終わる綴り (`src/app.ts`・`example.com`) も、その終わりまでをパスとみなす。変換結果で決める綴り (`main.go`) は、`.` だけを含む。
/// 行頭か空白の後の、短い拡張子 (`.rs,`) と隠しディレクトリ (`.github/`) の `.` も含む。`left` は左文脈
pub fn literals(chars : ArrayView[Char], left~ : String = "") -> Array[Bool] {
  let is_path = Array::make(chars.length(), false)
  let is_word = i => chars.get(i) is Some(c) && is_word(c)
  let mut in_path = false
  let mut at = 0
  while at < chars.length() {
    let mut end = at
    while end < chars.length() && chars[end] is ('.' | '/' | '~' | ':') {
      end += 1
    }
    let run = chars[at:end]
    if run is [] {
      in_path = in_path && !(chars[at] is (',' | '、' | ' '))
      if in_path {
        while chars.get(end)
              is Some('?' | '=' | '&' | '#' | '%' | '+' | '-' | '_' | '@') {
          end += 1
        }
        if end == at {
          // `zhao` を `←ao` にしない
          is_path[at] = is_word(at)
          end += 1
        } else {
          for i in at..<end {
            is_path[i] = is_word(end)
          }
        }
        at = end
      } else {
        at += 1
      }
      continue
    }
    let starts = run.contains('/') && run.any(c => c != '/')
    in_path = in_path || starts
    let followed = is_word(end)
    for i in at..<end {
      is_path[i] = starts || (in_path && (chars[i] is '/' || followed))
    }
    at = end
  }
  for name in names(chars) {
    // 変換で決める名前は、`.` だけを残す
    let start = if name.is_ambiguous { name.dot } else { name.start }
    let end = if name.is_ambiguous { name.dot + 1 } else { name.end }
    for i in start..<end {
      is_path[i] = true
    }
  }
  for at, c in chars {
    if c is '.' && is_dot_name(left, chars, at) {
      is_path[at] = true
    }
  }
  is_path
}

///|
/// 句点とみなさない拡張子の、最大の長さ。文の続き (`.sore,`) と区別するために短くする
const EXTENSION_LETTERS : Int32 = 3

///|
/// `at` の `.` が、行頭か空白の後にあり、後ろが、文字以外で終わる短い綴りか、`/` で終わる綴りか
fn is_dot_name(left : String, chars : ArrayView[Char], at : Int32) -> Bool {
  let before = if at > 0 { chars.get(at - 1) } else { left.iter().last() }
  guard before is (None | Some(' ' | '\n')) else { return false }
  let mut end = at + 1
  while chars.get(end) is Some(c) && c.is_ascii_alphabetic() {
    end += 1
  }
  let length = end - at - 1
  match chars.get(end) {
    Some('/') => length > 0
    Some(',' | ' ' | ')') => length > 0 && length <= EXTENSION_LETTERS
    _ => false
  }
}

///|
/// `literals` で決まらない `/` と、変換結果で決める `.` の解釈
pub(all) struct Separators {
  /// 日本語の区切りの `・` か `。` とみなす位置
  separators : Array[Int32]
  /// パス (`origin/main`・`main.go`) か日本語の区切り (`kyou/asita`・`sore.go`) かが、綴りからは決まらない位置。1 つの綴りの中では、まとめて同じ解釈にする
  ambiguous : Array[Array[Int32]]
}

///|
/// 数字に挟まれた `/` は、日付や分数なので、どちらの解釈にも含めない。
/// 前後がどちらもかなとして読める `.` は、前の綴りが英単語でなければ (`is_english`)、日本語の区切りとみなす (`kyou.go`)。
pub fn Separators::new(
  chars : ArrayView[Char],
  is_english~ : (String) -> Bool,
) -> Separators {
  let found = Separators::{ separators: [], ambiguous: [], }
  guard chars.iter().any(c => c is ('/' | '.')) else { return found }
  let literals = literals(chars)
  let names = names(chars)
  let is_digit = i => chars.get(i) is Some('0'..<='9')
  // かなで届いた打鍵は、パスではない
  let may_be_path = i => chars.get(i) is None || is_spelling(chars[i])
  for range in spellings(chars) {
    let (start, end) = range
    let has_word = chars[start:end].iter().any(is_word)
    let ambiguous = []
    for i in start..<end {
      match chars[i] {
        '.' =>
          if names.iter().find_first(name => name.dot == i) is Some(name) &&
            name.is_ambiguous {
            if !name.is_kana || is_english(name.stem(chars)) {
              ambiguous.push(i)
            } else {
              found.separators.push(i)
            }
          }
        '/' if !literals[i] && !(is_digit(i - 1) && is_digit(i + 1)) =>
          if has_word && may_be_path(i - 1) && may_be_path(i + 1) {
            ambiguous.push(i)
          } else {
            found.separators.push(i)
          }
        _ => ()
      }
    }
    if !(ambiguous is []) {
      found.ambiguous.push(ambiguous)
    }
  }
  found
}

///|
/// `at` の `/` を `・` に、`.` を `。` にする。
pub fn separate(chars : Array[Char], at : Array[Int32]) -> Array[Char] {
  let chars = chars.copy()
  for i in at {
    chars[i] = if chars[i] is '.' { '。' } else { '・' }
  }
  chars
}

///|
fn is_word(c : Char) -> Bool {
  c.is_ascii_alphabetic() || c.is_ascii_digit()
}

///|
fn is_spelling(c : Char) -> Bool {
  is_word(c) || c is ('/' | '.' | '-' | '_' | '~' | ':' | '@' | '+')
}

///|
/// パスに使う文字が続く範囲すべて
fn spellings(chars : ArrayView[Char]) -> Array[(Int32, Int32)] {
  let ranges = []
  let mut start = 0
  for end in 0..<=chars.length() {
    if chars.get(end) is Some(c) && is_spelling(c) {
      continue
    }
    if start < end {
      ranges.push((start, end))
    }
    start = end + 1
  }
  ranges
}

///|
/// 綴りの後に日本語が続いても (`app.tswohiraku`)、終わりがわかる拡張子。
/// `so` は、文の区切りの後の `それ` などと区別できないので含めない。
let extensions : ReadOnlyArray[String] = [
  "astro", "avif", "bash", "bat", "bmp", "bz2", "c", "cc", "cfg", "cjs", "conf",
  "cpp", "cs", "css", "csv", "cts", "dart", "db", "diff", "doc", "docx", "env", "epub",
  "ex", "exe", "exs", "fish", "flac", "gif", "go", "gradle", "graphql", "gz", "h",
  "hpp", "hs", "htm", "html", "ico", "ini", "ipynb", "jar", "java", "jpeg", "jpg",
  "js", "json", "jsonc", "jsonl", "jsx", "kt", "kts", "less", "lock", "log", "lua",
  "m4a", "mbt", "mbti", "md", "mdx", "mjs", "ml", "mov", "mp3", "mp4", "mts", "nix",
  "ogg", "otf", "patch", "pdf", "php", "pkg", "pl", "plist", "png", "pptx", "prisma",
  "properties", "proto", "ps1", "py", "pyi", "r", "rb", "rs", "rst", "sass", "scala",
  "scss", "service", "sh", "spec", "sql", "sqlite", "svelte", "svg", "swift", "tar",
  "tex", "tf", "toml", "ts", "tsv", "tsx", "ttf", "txt", "vim", "vue", "wasm", "wav",
  "webm", "webp", "woff", "woff2", "xls", "xlsx", "xml", "yaml", "yml", "zig", "zip",
  "zsh",
]

///|
/// 綴りの後に日本語が続いても、終わりがわかる TLD。助詞 (`de`・`to`) と同じ綴りは含めない。
let domains : ReadOnlyArray[String] = [
  "ai", "app", "co", "com", "dev", "edu", "gg", "gov", "info", "io", "jp", "me",
  "moe", "net", "org", "tv", "xyz",
]

///|
/// 拡張子か TLD の付いた名前。打鍵の末尾では、その途中 (`example.co`) も含む。
priv struct Name {
  start : Int32
  /// 拡張子か TLD の前の `.`
  dot : Int32
  end : Int32
  /// `.` の前と後ろの両方が、かなとして読めるか (`main.go`・`kyou.go`)
  is_kana : Bool
  /// `.` が文の区切りとも読めるか (`main.go`・`GitHub.gohan`)
  is_ambiguous : Bool
}

///|
/// `.` の前の、区切りを含まない綴り
fn Name::stem(self : Name, chars : ArrayView[Char]) -> String {
  let mut start = self.dot
  while start > self.start && !(chars[start - 1] is ('/' | '.')) {
    start -= 1
  }
  String::from_array(chars[start:self.dot])
}

///|
/// `chars` の中の名前すべて。後ろに続く打ちかけのローマ字で、終わりは変わらない。
fn names(chars : ArrayView[Char]) -> Array[Name] {
  let names : Array[Name] = []
  for range in spellings(chars) {
    let (from, to) = range
    let mut start = from
    for dot in from..<to {
      if chars[dot] != '.' ||
        dot == start ||
        chars[dot - 1] is ('.' | '/' | '~') {
        continue
      }
      let mut letters_end = dot + 1
      while chars.get(letters_end) is Some(c) && is_word(c) {
        letters_end += 1
      }
      let stem = chars[start:dot]
      let is_kana_stem = String::from_array(stem)
        .split("/")
        .all(part => {
          part.iter().all(c => c.is_ascii_digit()) ||
          @romaji.is_kana(part.to_owned().to_array())
        })
      let letters = chars[dot + 1:letters_end]
      let end = if letters is [] {
        // `src/app.` の続きは拡張子。`src/app.ts.` は文の終わり
        guard dot + 1 == chars.length() &&
          stem.contains('/') &&
          !is_kana_stem &&
          !names.iter().any(name => name.end == dot) else {
          continue
        }
        letters_end
      } else if suffix_end(chars, dot, letters_end) is Some(end) {
        end
      } else {
        if is_kana_stem && @romaji.is_kana(letters) {
          start = dot + 1
        }
        continue
      }
      let is_kana_after = @romaji.is_readable(chars[:letters_end], dot + 1)
      // `GitHub.gohan` の `go`
      let is_kana_suffix = end < letters_end &&
        is_kana_after &&
        @romaji.is_kana(chars[dot + 1:end])
      let is_ambiguous = is_kana_stem || is_kana_suffix
      if !is_ambiguous {
        // `foo.tar.gz` の `foo.tar`
        for i, name in names {
          if name.start == start {
            names[i] = { ..name, is_ambiguous: false, }
          }
        }
      }
      names.push({
        start,
        dot,
        end,
        is_kana: is_kana_stem && is_kana_after,
        is_ambiguous,
      })
      if end < letters_end {
        start = end
      }
    }
  }
  names
}

///|
/// `dot` の `.` に続く拡張子か TLD の終わり。`letters_end` は、`.` に続く英数字の終わり
fn suffix_end(
  chars : ArrayView[Char],
  dot : Int32,
  letters_end : Int32,
) -> Int32? {
  let typed = String::from_array(chars[dot + 1:letters_end]).to_lower()
  // 全体がかなとして読めなければ、同じ子音が続いても、促音 (`net|to`) ではない (`com|mo`・`json|no`)
  let is_kana = @romaji.is_readable(chars[:letters_end], dot + 1)
  // 後ろに続くのは、ローマ字だけ
  let ends_at = end => {
    end == letters_end ||
    (
      @romaji.is_readable(chars[:letters_end], end) &&
      (
        !@romaji.splits_kana(chars, end) ||
        (chars[end - 1] == chars[end] && !is_kana)
      )
    )
  }
  let mut found : Int32? = None
  for suffixes in [extensions, domains] {
    for suffix in suffixes {
      if letters_end == chars.length() && suffix.has_prefix(typed) {
        return Some(letters_end)
      }
      let end = dot + 1 + suffix.length()
      if typed.has_prefix(suffix) && end > found.unwrap_or(0) && ends_at(end) {
        found = Some(end)
      }
    }
  }
  found
}

///|
/// `dot` の `.` に続く拡張子か TLD の終わり。日本語の区切りとみなした `.` は、`。` になっている。
pub fn name_end(symbols : ArrayView[Char], dot : Int32) -> Int32? {
  names(symbols)
  .iter()
  .find_first(name => name.dot == dot)
  .map(name => name.end)
}

///|
/// `at` から `end` までが、変数名 (`ime_bench`)・パス・URL の一部か。`.` と `/` は、文の区切りなら `。` と `・` になっている。
pub fn is_identifier(
  symbols : ArrayView[Char],
  at : Int32,
  end : Int32,
) -> Bool {
  let is_word_at = i => symbols.get(i) is Some(c) && is_word(c)
  // `-` でつないだ綴り (`feat/android-ui`) の全体が、`/` の隣にあるか
  let part = c => is_word(c) || c is ('-' | '_')
  let continues = match symbols.get(end) {
    Some('-') => symbols[end:].iter().drop_while(part).next() is Some('/')
    Some('_') => is_word_at(end + 1)
    Some(':') => symbols.get(end + 1) is Some('/')
    Some('.' | '/') => true
    _ => false
  }
  continues ||
  (match symbols.get(at - 1) {
    Some('-') => symbols[:at].rev_iter().drop_while(part).next() is Some('/')
    Some('_') => is_word_at(at - 2)
    Some('.' | '/') => true
    _ => false
  })
}

///|
/// 単語の区切りを大文字で示す綴り (`camelCase`) か。日本語に続く略語 (`konoAPI`) は含まない。
pub fn is_camel_case(symbols : ArrayView[Char]) -> Bool {
  for i in 2..<symbols.length() {
    if symbols[i - 2].is_ascii_lowercase() &&
      symbols[i - 1].is_ascii_uppercase() &&
      symbols[i].is_ascii_lowercase() {
      return true
    }
  }
  false
}
