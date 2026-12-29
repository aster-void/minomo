///|
/// 環境変数 `MINOMO_ENGINE` で選んだエンジンを読み込む。
pub fn load() -> &@engine.Engine raise {
  match @env.get_env_var("MINOMO_ENGINE").unwrap_or("kurione") {
    "kurione" =>
      @engine_kurione.Kurione::load(
        dictionary=env("MINOMO_DICTIONARY"),
        model=env("MINOMO_MODEL"),
      )
      as &@engine.Engine
    "plain-zenz" =>
      @engine_plain_zenz.PlainZenz::load(model=env("MINOMO_MODEL"))
      as &@engine.Engine
    name => fail("MINOMO_ENGINE は kurione か plain-zenz: \{name}")
  }
}

///|
fn env(name : String) -> String raise {
  match @env.get_env_var(name) {
    Some(value) => value
    None => fail("環境変数 \{name} が無い")
  }
}
