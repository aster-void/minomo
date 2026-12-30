///|
/// パスか URL の一部なので、日本語の記号に置き換えない文字か。
/// `/` と `.` `~` `:` が隣り合えば (`./..`・`~/`・`https://`)、そこから次の `,` か空白までをパスとみなす。
/// パスの中でも、後ろに英数字が続かない `.` `?` などは、文の記号とみなす。
/// `/` を含み拡張子で終わる綴り (`src/app.ts`) も、拡張子までをパスとみなす。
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
  for range in spellings(chars) {
    let (start, end) = range
    if !chars[start:end].contains('/') {
      continue
    }
    for at in start..<end {
      if chars[at] is '.' && extension_end(chars, start, at) is Some(end) {
        for i in start..<end {
          is_path[i] = true
        }
      }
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
/// `literals` で決まらない `/` の解釈
pub(all) struct Slashes {
  /// 日本語の区切りの `・` とみなす `/` の位置
  separators : Array[Int32]
  /// パス (`origin/main`) か `・` (`kyou/asita`) かが、綴りからは決まらない `/` の位置。1 つの綴りの中の `/` は、まとめて同じ解釈にする
  ambiguous : Array[Array[Int32]]
}

///|
/// 数字に挟まれた `/` は、日付や分数なので、どちらの解釈にも含めない。
pub fn Slashes::new(chars : ArrayView[Char]) -> Slashes {
  let slashes = Slashes::{ separators: [], ambiguous: [], }
  guard chars.contains('/') else { return slashes }
  let literals = literals(chars)
  let is_digit = i => chars.get(i) is Some('0'..<='9')
  // かなで届いた打鍵は、パスではない
  let may_be_path = i => chars.get(i) is None || is_spelling(chars[i])
  for range in spellings(chars) {
    let (start, end) = range
    let has_word = chars[start:end].iter().any(is_word)
    let ambiguous = []
    for i in start..<end {
      if chars[i] != '/' || literals[i] || (is_digit(i - 1) && is_digit(i + 1)) {
        continue
      }
      if has_word && may_be_path(i - 1) && may_be_path(i + 1) {
        ambiguous.push(i)
      } else {
        slashes.separators.push(i)
      }
    }
    if !(ambiguous is []) {
      slashes.ambiguous.push(ambiguous)
    }
  }
  slashes
}

///|
/// `at` の `/` を `・` にする。
pub fn separate(chars : Array[Char], at : Array[Int32]) -> Array[Char] {
  let chars = chars.copy()
  for i in at {
    chars[i] = '・'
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
/// `start` から始まる綴りの、`dot` の `.` に続く拡張子の終わり。
/// ローマ字とも読める綴り (`kyou/asita.go`) は、文の続きと区別できないので含めない。
fn extension_end(chars : ArrayView[Char], start : Int32, dot : Int32) -> Int32? {
  let mut letters_end = dot + 1
  while chars.get(letters_end) is Some(c) && is_word(c) {
    letters_end += 1
  }
  let typed = String::from_array(chars[dot + 1:letters_end]).to_lower()
  // 後ろに続くのは、ローマ字だけ
  let ends_at = end => {
    end == letters_end ||
    (
      @romaji.is_readable(chars[:letters_end], end) &&
      !@romaji.splits_kana(chars, end)
    )
  }
  let mut found : Int32? = None
  for extension in extensions {
    let end = dot + 1 + extension.length()
    if typed.has_prefix(extension) && end > found.unwrap_or(0) && ends_at(end) {
      found = Some(end)
    }
  }
  let is_japanese = @romaji.is_readable(chars[:letters_end], dot + 1) &&
    String::from_array(chars[start:dot])
    .split("/")
    .all(part => @romaji.is_kana(part.to_owned().to_array()))
  if is_japanese {
    None
  } else {
    found
  }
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
