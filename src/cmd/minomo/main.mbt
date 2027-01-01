///|
/// 接続の実装を選ぶ場所。エンジンは `engines`、プラグインは `plugins/enabled` で選ぶ。
fn main {
  try {
    let ctx = @ctx.Ctx::load(@unix.platform())
    let (bus, address) : (@dbus.Bus, String) = match @env.args() {
      [_] => (Session, ctx.required_env("DBUS_SESSION_BUS_ADDRESS"))
      [_, "--ibus"] => (IBus, ctx.required_env("IBUS_ADDRESS"))
      _ => fail("usage: minomo [--ibus]")
    }
    let engine : &@engine.Engine = @engines.load(ctx)
    let plugins = @enabled.plugins(ctx, is_english=text => {
      engine.is_english(text)
    })
    let engine = @plugins.plug(engine, plugins)
    @connection.run(@dbus.DBus::connect(bus, address~), open=() => {
      @session.Session::new(engine, plugins, notice?=ctx.config_error)
    })
  } catch {
    error => abort("minomo: \{Repr(error)}")
  }
}
