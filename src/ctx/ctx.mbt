///|
/// OS の機能。OS ごとの実装は `platform/` にある。
pub(all) struct Platform {
  /// 環境変数
  env : (String) -> String?
  /// ミリ秒
  now : () -> UInt64
  /// ファイルを読む。ファイルが無ければ None
  read : (String) -> Bytes? raise
  /// ファイルに追記する。無ければ、本人だけが読めるファイルを作る。成功したかを返す
  append : (String, String) -> Bool
}

///|
/// 起動するときに 1 回作り、OS の機能と設定を渡すためのもの。
pub(all) struct Ctx {
  platform : Platform
  config : @config.Config
  /// 設定のファイルを使えなかった理由。このとき `config` は既定の設定
  config_error : String?
}

///|
/// 環境変数の値。無ければエラーにする
pub fn Ctx::required_env(self : Ctx, name : String) -> String raise {
  match (self.platform.env)(name) {
    Some(value) => value
    None => fail("環境変数 \{name} が無い")
  }
}

///|
/// `$XDG_CONFIG_HOME/minomo/config.toml` の設定を読む。
/// 起動を止めると文字を入力できなくなるので、設定に誤りがあれば既定の設定を使う。
pub fn Ctx::load(platform : Platform) -> Ctx {
  let default = @config.Config::default()
  guard config_path(platform.env) is Some(path) else {
    return { platform, config: default, config_error: None, }
  }
  try read_config(platform, path) catch {
    error => {
      let reason = match error {
        @config.ConfigError::ConfigError(reason) => reason
        error => error.to_string()
      }
      { platform, config: default, config_error: Some("\{path}: \{reason}"), }
    }
  } noraise {
    config => { platform, config, config_error: None, }
  }
}

///|
fn read_config(platform : Platform, path : String) -> @config.Config raise {
  match (platform.read)(path) {
    Some(bytes) => @config.Config::parse(@utf8.decode(bytes))
    None => @config.Config::default()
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
