///|
/// UI の実装を選ぶ唯一の場所。エンジンは `engines`、プラグインは `plugins/enabled` で選ぶ。
fn main {
  try {
    let ctx = @ctx.Ctx::load(@unix.platform())
    let (bus, address) : (@server.Bus, String) = match @env.args() {
      [_] => (Session, ctx.required_env("DBUS_SESSION_BUS_ADDRESS"))
      [_, "--ibus"] => (IBus, ctx.required_env("IBUS_ADDRESS"))
      _ => fail("usage: minomo [--ibus]")
    }
    @server.run(ctx, @engines.load(ctx), @enabled.plugins(ctx), bus, address~)
  } catch {
    error => abort("minomo: \{Repr(error)}")
  }
}
