///|
fn load(env : Map[String, String], files : Map[String, String]) -> @ctx.Ctx {
  @ctx.Ctx::load({
    env: name => env.get(name),
    now: () => 0,
    read: path => files.get(path).map(text => @utf8.encode(text)),
    append: (_, _) => false,
  })
}

///|
test "設定のファイルの場所" {
  let config = "record = \"/typos.jsonl\""
  let cases = [
    ({ "XDG_CONFIG_HOME": "/xdg", "HOME": "/home/a" }, "/xdg"),
    ({ "HOME": "/home/a" }, "/home/a/.config"),
    ({ "XDG_CONFIG_HOME": "", "HOME": "/home/a" }, "/home/a/.config"),
    ({ "XDG_CONFIG_HOME": "xdg", "HOME": "/home/a" }, "/home/a/.config"),
  ]
  for case in cases {
    let ctx = load(case.0, Map([("\{case.1}/minomo/config.toml", config)]))
    assert_eq(ctx.config.record, Some("/typos.jsonl"))
  }
}

///|
test "設定のファイルが無いときと、誤りがあるときは既定の設定を使う" {
  let env = { "HOME": "/home/a" }
  let ctx = load(env, {})
  assert_eq(ctx.config, @config.Config::default())
  assert_eq(ctx.config_error, None)
  let ctx = load(env, { "/home/a/.config/minomo/config.toml": "recod = 1" })
  assert_eq(ctx.config, @config.Config::default())
  assert_eq(
    ctx.config_error,
    Some("/home/a/.config/minomo/config.toml: 知らない項目: recod"),
  )
}
