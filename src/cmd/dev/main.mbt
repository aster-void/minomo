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
      options=[
        OptionArg(
          "config",
          about="--convert と --regression で使う config.toml。指定しなければ、既定の設定を使う",
        ),
      ],
      groups=[
        ArgGroup("mode", required=true, multiple=false, args=[
          "type-chars", "convert", "regression",
        ]),
      ],
    ),
  )
  let ctx = @ctx.Ctx::load(@unix.platform())
  let config = matches.values.get("config").bind(paths => paths.get(0))
  if matches.flags.get_or_default("regression", false) {
    regression(engine(ctx, config))
    return
  }
  let process = if matches.flags.get_or_default("type-chars", false) {
    let client = if matches.flags.get_or_default("fcitx5", false) {
      Client::connect(Fcitx5, ctx.required_env("DBUS_SESSION_BUS_ADDRESS"))
    } else {
      Client::connect(IBus, ctx.required_env("IBUS_ADDRESS"))
    }
    (left, raw) => client.type_line(left, raw)
  } else {
    let engine = engine(ctx, config)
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
/// 利用者の設定によって結果が変わらないように、設定は `--config` で指定したファイルだけから読む。
fn engine(ctx : @ctx.Ctx, path : String?) -> &@engine.Engine raise {
  let config = match path {
    Some(path) => @config.Config::parse(@utf8.decode(@unix.read_file(path)))
    None => @config.Config::default()
  }
  let ctx = { ..ctx, config, }
  @plugins.plug(@engines.load(ctx), @enabled.plugins(ctx))
}
