///|
fn load(
  env : Map[String, String],
  files : Map[String, String],
) -> (@config.Config, String?) {
  load_config(name => env.get(name), read=path => {
    files.get(path).map(text => @utf8.encode(text))
  })
}

///|
test "設定のファイルの場所" {
  let cases = [
    ({ "XDG_CONFIG_HOME": "/xdg", "HOME": "/home/a" }, "/xdg"),
    ({ "HOME": "/home/a" }, "/home/a/.config"),
    ({ "XDG_CONFIG_HOME": "", "HOME": "/home/a" }, "/home/a/.config"),
    ({ "XDG_CONFIG_HOME": "xdg", "HOME": "/home/a" }, "/home/a/.config"),
  ]
  for case in cases {
    let (config, _) = load(
      case.0,
      Map([("\{case.1}/minomo/config.toml", "record = \"/typos.jsonl\"")]),
    )
    assert_eq(config.record, Some("/typos.jsonl"))
  }
}

///|
test "設定のファイルが無いときと、誤りがあるときは既定の設定を使う" {
  let env = { "HOME": "/home/a" }
  let default = @config.Config::default()
  assert_eq(load(env, {}), (default, None))
  assert_eq(
    load(env, { "/home/a/.config/minomo/config.toml": "recod = 1" }),
    (
      default,
      Some("/home/a/.config/minomo/config.toml: 知らない項目: recod"),
    ),
  )
}
