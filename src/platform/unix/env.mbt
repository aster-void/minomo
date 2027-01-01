///|
/// 環境変数の値。無ければエラーにする
pub fn required_env(name : String) -> String raise {
  guard @env.get_env_var(name) is Some(value) else {
    fail("環境変数 \{name} が無い")
  }
  value
}
