///|
async fn main {
  let matches = @argparse.parse(
    Command(
      "dev.sh",
      about="stdin を 1 行ずつ変換し、結果を stdout に、エラーを stderr に出力する。行は「打鍵」か「左文脈<TAB>打鍵」",
      flags=[
        FlagArg(
          "type-chars",
          about="IBus 経由で 1 文字ずつ打鍵し、行末で Enter を押す。行の中の空白は Space キー (変換)。<BS> <Esc> <Left> <Up> <Down> <S-Esc> <S-Space> <Henkan> <Muhenkan> <Zenkaku_Hankaku> <F6>〜<F10> <C-a> <C-h> <C-m> <C-[> <FocusOut> も使える。<Candidates> は、表示中の IBus の候補窓の内容か、fcitx5 の補助テキストを出力する",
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
        FlagArg(
          "regression",
          about="stdin から「打鍵<TAB>期待値」か「打鍵<TAB>期待値<TAB>左文脈」の行 (regression/*.tsv) を読み、--convert の結果が違う行だけを、行の後ろに結果を付けて出力する。空行と # で始まる行は読まない",
        ),
      ],
      groups=[
        ArgGroup("mode", required=true, multiple=false, args=[
          "type-chars", "convert", "regression",
        ]),
      ],
    ),
  )
  if matches.flags.get_or_default("regression", false) {
    regression(@plugins.plug(@engines.load(), @enabled.plugins()))
    return
  }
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
async fn regression(engine : &@engine.Engine) -> Unit {
  let mut total = 0
  let mut failed = 0
  while stdin.text.read_line() is Some(line) {
    if line == "" || line.has_prefix("#") {
      continue
    }
    let (raw, expected, left) = match line.split("\t").to_array() {
      [raw, expected] => (raw, expected, "")
      [raw, expected, left] => (raw, expected, left.to_owned())
      _ => fail("打鍵と期待値の組でない行: \{line}")
    }
    let { text, errors, } = convert(engine, left, raw.to_owned())
    total += 1
    if expected != text || !(errors is []) {
      failed += 1
      println("\{line}\t\{text}")
    }
    for error in errors {
      eprintln("\{raw}: \{error}")
    }
  }
  eprintln("\{total} 件中 \{failed} 件が不一致")
  if failed > 0 {
    @env.exit(1)
  }
}

///|
fn env(name : String) -> String raise {
  match @env.get_env_var(name) {
    Some(value) => value
    None => fail("環境変数 \{name} が無い")
  }
}
