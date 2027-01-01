///|
/// 変換結果の書式
#derive(Eq, Debug)
pub(all) struct Format {
  /// 日本語と英数字の間のスペース (`Git を使う`)
  space_japanese_english : Bool
  /// 数字と単位の間のスペース (`10 kg`)
  space_units : Bool
  /// 半角の括弧の外側のスペース (`助け (tasuke) です`)
  space_parentheses : Bool
  /// 英単語を辞書の表記にするか (`github` → `GitHub`)。false なら打鍵のまま
  names : Bool
  /// `…` の表記
  ellipsis : String
}

///|
#derive(Eq, Debug)
pub(all) struct Config {
  /// 打ち間違いを記録するファイルの絶対パス。None なら記録しない
  record : String?
  format : Format
}

///|
pub fn Config::default() -> Config {
  {
    record: None,
    format: {
      space_japanese_english: true,
      space_units: true,
      space_parentheses: true,
      names: true,
      ellipsis: "...",
    },
  }
}

///|
/// config.toml の内容と、使えなかった項目の理由。書いていない項目と、知らない項目・型の違う値は既定の値にする。
pub fn Config::parse(text : String) -> (Config, Array[String]) {
  let table = try @toml.parse(text) catch {
    error =>
      return (Config::default(), ["TOML として読めない: \{error}"])
  } noraise {
    TomlTable(table) => table
    _ => return (Config::default(), ["TOML のテーブルでない"])
  }
  let mut config = Config::default()
  let errors = []
  for name, value in table {
    match (name, value) {
      ("record", TomlString(path)) if path.has_prefix("/") =>
        config = { ..config, record: Some(path), }
      ("record", _) => errors.push("record は絶対パス")
      ("format", TomlTable(table)) =>
        config = { ..config, format: config.format.with_items(table, errors), }
      ("format", _) => errors.push("format はテーブル")
      _ => errors.push("知らない項目: \{name}")
    }
  }
  (config, errors)
}

///|
fn Format::with_items(
  self : Format,
  table : Map[String, @toml.TomlValue],
  errors : Array[String],
) -> Format {
  let mut format = self
  for name, value in table {
    match (name, value) {
      ("space_japanese_english", TomlBoolean(value)) =>
        format = { ..format, space_japanese_english: value, }
      ("space_units", TomlBoolean(value)) =>
        format = { ..format, space_units: value, }
      ("space_parentheses", TomlBoolean(value)) =>
        format = { ..format, space_parentheses: value, }
      ("names", TomlBoolean(value)) => format = { ..format, names: value, }
      ("ellipsis", TomlString(value)) => format = { ..format, ellipsis: value, }
      (
        "space_japanese_english"
        | "space_units"
        | "space_parentheses"
        | "names",
        _,
      ) => errors.push("format.\{name} は true か false")
      ("ellipsis", _) => errors.push("format.ellipsis は文字列")
      _ => errors.push("知らない項目: format.\{name}")
    }
  }
  format
}
