///|
/// UI の実装を選ぶ唯一の場所。エンジンは `engines`、プラグインは `plugins/enabled` で選ぶ。
fn main {
  try {
    let engine = @engines.load()
    let plugins = @enabled.plugins()
    match @env.args() {
      [_] =>
        @server.run(
          engine,
          plugins,
          Session,
          address=env("DBUS_SESSION_BUS_ADDRESS"),
        )
      [_, "--ibus"] =>
        @server.run(engine, plugins, IBus, address=env("IBUS_ADDRESS"))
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
