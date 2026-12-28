///|
/// 環境変数 `MUSHIN_ENGINE` で選んだエンジンを読み込む。
pub fn load() -> &@engine.Engine raise {
  match @env.get_env_var("MUSHIN_ENGINE").unwrap_or("lattice") {
    "lattice" =>
      @engine_lattice.Lattice::load(
        dictionary=env("MUSHIN_DICTIONARY"),
        model=env("MUSHIN_MODEL"),
      )
      as &@engine.Engine
    "zenz" =>
      @engine_zenz.Generative::load(model=env("MUSHIN_MODEL"))
      as &@engine.Engine
    name => fail("MUSHIN_ENGINE は lattice か zenz: \{name}")
  }
}

///|
fn env(name : String) -> String raise {
  match @env.get_env_var(name) {
    Some(value) => value
    None => fail("環境変数 \{name} が無い")
  }
}
