///|
/// `$XDG_CONFIG_HOME/minomo/config.toml` の設定と、設定のファイルを使えなかった理由。
/// 起動を止めると文字を入力できなくなるので、設定に誤りがあれば既定の設定を使う。
fn load_config(
  env : (String) -> String?,
  read~ : (String) -> Bytes? raise,
) -> (@config.Config, String?) {
  let default = @config.Config::default()
  guard config_path(env) is Some(path) else { return (default, None) }
  try
    read(path).map(bytes => @config.Config::parse(@utf8.decode(bytes)))
  catch {
    error => {
      let reason = match error {
        @config.ConfigError::ConfigError(reason) => reason
        error => error.to_string()
      }
      (default, Some("\{path}: \{reason}"))
    }
  } noraise {
    config => (config.unwrap_or(default), None)
  }
}

///|
/// XDG Base Directory の仕様では、相対パスの `XDG_CONFIG_HOME` は無視する。
fn config_path(env : (String) -> String?) -> String? {
  let base = match (env("XDG_CONFIG_HOME"), env("HOME")) {
    (Some(base), _) if base.has_prefix("/") => base
    (_, Some(home)) if home != "" => "\{home}/.config"
    _ => return None
  }
  Some("\{base}/minomo/config.toml")
}
