///|
/// `$XDG_CONFIG_HOME/minomo/config.toml` の設定と、使えなかった項目があればその理由。
/// 起動を止めると文字を入力できなくなるので、使えなかった項目は既定の値にする。
fn load_config(
  env : (String) -> String?,
  read~ : (String) -> Bytes? raise,
) -> (@config.Config, String?) {
  let default = @config.Config::default()
  guard config_path(env) is Some(path) else { return (default, None) }
  let (config, errors) = try
    read(path).map(bytes => @config.Config::parse(@utf8.decode(bytes)))
  catch {
    error => (default, [error.to_string()])
  } noraise {
    parsed => parsed.unwrap_or((default, []))
  }
  let notice = if errors is [] {
    None
  } else {
    Some("\{path}: \{errors.join("、")}")
  }
  (config, notice)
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
