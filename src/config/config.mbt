///|
#derive(Eq, Debug)
pub(all) enum EngineKind {
  Kurione
  PlainZenz
}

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
  engine : EngineKind
  /// 打ち間違いを記録するファイルの絶対パス。None なら記録しない
  record : String?
  format : Format
}

///|
pub fn Config::default() -> Config {
  {
    engine: Kurione,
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
#derive(Eq, Debug)
pub(all) suberror ConfigError {
  ConfigError(String)
}

///|
/// config.toml の内容を読む。書いていない項目は既定の値にする。知らない項目と、型の違う値はエラーにする。
pub fn Config::parse(text : String) -> Config raise ConfigError {
  let table = try @toml.parse(text) catch {
    error => raise ConfigError("TOML として読めない: \{error}")
  } noraise {
    TomlTable(table) => table
    _ => raise ConfigError("TOML のテーブルでない")
  }
  let mut config = Config::default()
  for name, value in table {
    config = match (name, value) {
      ("engine", TomlString("kurione")) => { ..config, engine: Kurione, }
      ("engine", TomlString("plain-zenz")) => { ..config, engine: PlainZenz, }
      ("engine", _) =>
        raise ConfigError("engine は \"kurione\" か \"plain-zenz\"")
      ("record", TomlString(path)) if path.has_prefix("/") =>
        { ..config, record: Some(path), }
      ("record", _) => raise ConfigError("record は絶対パス")
      ("format", TomlTable(table)) =>
        { ..config, format: Format::parse(table, config.format), }
      ("format", _) => raise ConfigError("format はテーブル")
      _ => raise ConfigError("知らない項目: \{name}")
    }
  }
  config
}

///|
fn Format::parse(
  table : Map[String, @toml.TomlValue],
  default : Format,
) -> Format raise ConfigError {
  let mut format = default
  for name, value in table {
    format = match (name, value) {
      ("space_japanese_english", TomlBoolean(value)) =>
        { ..format, space_japanese_english: value, }
      ("space_units", TomlBoolean(value)) => { ..format, space_units: value, }
      ("space_parentheses", TomlBoolean(value)) =>
        { ..format, space_parentheses: value, }
      ("names", TomlBoolean(value)) => { ..format, names: value, }
      ("ellipsis", TomlString(value)) => { ..format, ellipsis: value, }
      (
        "space_japanese_english"
        | "space_units"
        | "space_parentheses"
        | "names",
        _,
      ) => raise ConfigError("format.\{name} は true か false")
      ("ellipsis", _) => raise ConfigError("format.ellipsis は文字列")
      _ => raise ConfigError("知らない項目: format.\{name}")
    }
  }
  format
}
