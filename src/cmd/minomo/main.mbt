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
    let plugins = @enabled.plugins(ctx)
    let engine = @plugins.plug(@engines.load(ctx), plugins)
    @connection.run(@dbus.DBus::connect(bus, address~), open=() => {
      @session.Session::new(engine, plugins, notice?=ctx.config_error)
    })
  } catch {
    error => abort("minomo: \{Repr(error)}")
  }
}
