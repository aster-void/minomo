///|
/// エンジンと接続の実装を選ぶ場所。プラグインは `plugins/enabled` で選ぶ。
fn main {
  try {
    let (bus, address) : (@dbus.Bus, String) = match @env.args() {
      [_] => (Session, @unix.required_env("DBUS_SESSION_BUS_ADDRESS"))
      [_, "--ibus"] => (IBus, @unix.required_env("IBUS_ADDRESS"))
      _ => fail("usage: minomo [--ibus]")
    }
    let ({ format, record, }, notice) = load_config(
      @env.get_env_var,
      read=@unix.read_file_if_exists,
    )
    let engine : &@engine.Engine = @engine_kurione.Kurione::load(
      dictionary=@dictionary.Dictionary::parse(
        @unix.read_file(@unix.required_env("MINOMO_DICTIONARY")),
      ),
      model=@unix.required_env("MINOMO_MODEL"),
      names=format.names,
    )
    let plugins = @enabled.plugins(format, is_english=text => {
      engine.is_english(text)
    })
    if record is Some(path) {
      // 打ったままのキーを記録するので、キーを置き換えるプラグインより外側に置く
      plugins.insert(
        0,
        @record.Record::new(
          append=line => @unix.append_file(path, line),
          now=@env.now,
        ),
      )
    }
    let engine = @plugins.plug(engine, plugins)
    @connection.run(@dbus.DBus::connect(bus, address~), open=() => {
      @session.Session::new(engine, plugins, notice?)
    })
  } catch {
    error => abort("minomo: \{Repr(error)}")
  }
}
