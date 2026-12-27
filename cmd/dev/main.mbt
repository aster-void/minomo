///|
async fn main {
  let matches = @argparse.parse(
    Command(
      "dev.sh",
      about="stdin を 1 行ずつ変換し、結果を stdout に、エラーを stderr に出力する",
      flags=[
        FlagArg(
          "type-chars",
          about="IBus 経由で 1 文字ずつ打鍵し、行末で Enter を押す。行の中の空白は Space キー (変換)",
        ),
        FlagArg(
          "convert",
          about="IBus を使わず、行をまとめてエンジンに渡す。かなも可",
        ),
      ],
      groups=[
        ArgGroup("mode", required=true, multiple=false, args=[
          "type-chars", "convert",
        ]),
      ],
    ),
  )
  let process = if matches.flags.get_or_default("type-chars", false) {
    let client = Client::connect(env("IBUS_ADDRESS"))
    line => client.type_line(line)
  } else {
    let engine = @engine_zenz.Zenz::load(env("MUSHIN_MODEL"))
    line => convert(engine, line)
  }
  let mut failed = false
  while stdin.text.read_line() is Some(line) {
    let { text, errors, } = process(line)
    println(text)
    for error in errors {
      eprintln("\{line}: \{error}")
      failed = true
    }
  }
  if failed {
    @env.exit(1)
  }
}

///|
priv struct Output {
  text : String
  errors : Array[String]
}

///|
fn convert(engine : &@engine.Engine, raw : String) -> Output {
  try engine.live({ left: "", raw, }) catch {
    EngineError(reason) => { text: "", errors: [reason], }
  } noraise {
    text => { text, errors: [], }
  }
}

///|
fn env(name : String) -> String raise {
  match @env.get_env_var(name) {
    Some(value) => value
    None => fail("環境変数 \{name} が無い")
  }
}
