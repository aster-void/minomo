///|
async fn main {
  let matches = @argparse.parse(
    Command(
      "dev.sh",
      about="stdin を 1 行ずつ変換し、結果を stdout に、エラーを stderr に出力する。行は「打鍵」か「左文脈<TAB>打鍵」",
      flags=[
        FlagArg(
          "type-chars",
          about="IBus 経由で 1 文字ずつ打鍵し、行末で Enter を押す。行の中の空白は Space キー (変換)。<BS> <Esc> <Left> <Up> <Down> <S-Esc> <S-Space> <Henkan> <Muhenkan> <Zenkaku_Hankaku> <F6>〜<F10> <C-a> <C-h> <C-m> <C-[> <FocusOut> も使える。<Candidates> は、表示中の IBus の候補窓の内容を出力する",
        ),
        FlagArg(
          "fcitx5",
          about="--type-chars で IBus の代わりに fcitx5 を使う",
          requires=["type-chars"],
        ),
        FlagArg(
          "convert",
          about="IBus を使わず、行をまとめて変換する。かなも可",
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
    let client = if matches.flags.get_or_default("fcitx5", false) {
      Client::connect(Fcitx5, env("DBUS_SESSION_BUS_ADDRESS"))
    } else {
      Client::connect(IBus, env("IBUS_ADDRESS"))
    }
    (left, raw) => client.type_line(left, raw)
  } else {
    let engine = @plugins.plug(@engines.load(), @enabled.plugins())
    (left, raw) => convert(engine, left, raw)
  }
  let mut failed = false
  while stdin.text.read_line() is Some(line) {
    let { text, errors, } = match line.split_once("\t") {
      Some((left, raw)) => process(left.to_owned(), raw.to_owned())
      None => process("", line)
    }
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
fn convert(engine : &@engine.Engine, left : String, raw : String) -> Output {
  try engine.live({ left, symbols: raw, }) catch {
    EngineError(reason) => { text: "", errors: [reason], }
  } noraise {
    { text, .. } => { text, errors: [], }
  }
}

///|
fn env(name : String) -> String raise {
  match @env.get_env_var(name) {
    Some(value) => value
    None => fail("環境変数 \{name} が無い")
  }
}
