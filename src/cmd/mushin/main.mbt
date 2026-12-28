///|
/// UI・エンジン・middleware の実装を選ぶ唯一の場所。
fn main {
  try {
    let engine = @engine_zenz.Zenz::load(env("MUSHIN_MODEL"))
    let middlewares : Array[&@middleware.Middleware] = [
      @ime_switch.ImeSwitch::new(),
    ]
    match @env.args() {
      [_] =>
        @server.run(
          engine,
          middlewares,
          Session,
          address=env("DBUS_SESSION_BUS_ADDRESS"),
        )
      [_, "--ibus"] =>
        @server.run(engine, middlewares, IBus, address=env("IBUS_ADDRESS"))
      _ => fail("usage: mushin [--ibus]")
    }
  } catch {
    error => abort("mushin: \{Repr(error)}")
  }
}

///|
fn env(name : String) -> String raise {
  match @env.get_env_var(name) {
    Some(value) => value
    None => fail("環境変数 \{name} が無い")
  }
}
