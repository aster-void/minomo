///|
async fn main {
  let matches = @argparse.parse(
    Command(
      "dev.sh",
      about="stdin を 1 行ずつ変換し、結果を stdout に、エラーを stderr に出力する。行は「打鍵」か「左文脈<TAB>打鍵」",
      flags=[
        FlagArg(
          "type-chars",
          about="IBus 経由で 1 文字ずつ打鍵し、行末で Enter を押す。左文脈の中の <Cursor> の後ろは、カーソルの右の文章にする。行の中の空白は Space キー (変換)。<BS> <Esc> <Left> <Up> <Down> <Tab> <S-Esc> <S-Space> <Henkan> <Muhenkan> <Zenkaku_Hankaku> <F6>〜<F10> <C-a> <C-h> <C-m> <C-[> <FocusOut> も使える。<Candidates> は、候補の一覧の表示中のページを `[a|*b]` の形で出力する (`*` は選択中)。<Click> は、表示中のページの 2 番目の候補をクリックする。<NextPage> は、候補ウィンドウの次のページのボタンを押す。<Burst> の後は、行末の Enter まで、応答もライブ変換も待たずに打鍵する (Minomo が処理しないキーは出力に現れない)",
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
          "candidates",
          about="IBus を使わず、行ごとに、ライブ変換の結果・変換キーで選べる候補・F6〜F10 の結果をタブ区切りで出力する",
        ),
        FlagArg(
          "scores",
          about="IBus を使わず、行ごとに、zenz が採点した変換候補と点を点の高い順に出力する",
        ),
        FlagArg(
          "regression",
          about="stdin から「打鍵<TAB>期待値」か「打鍵<TAB>期待値<TAB>左文脈」の行 (regression/*.tsv) を読み、--convert の結果が違う行だけを、行の後ろに結果を付けて出力する。空行と # で始まる行は読まない",
        ),
      ],
      options=[
        OptionArg(
          "config",
          about="--type-chars 以外で使う config.toml。指定しなければ、既定の設定を使う",
          conflicts_with=["type-chars"],
        ),
      ],
      groups=[
        ArgGroup("mode", required=true, multiple=false, args=[
          "type-chars", "convert", "candidates", "scores", "regression",
        ]),
      ],
    ),
  )
  let config = matches.values.get("config").bind(paths => paths.get(0))
  if matches.flags.get_or_default("regression", false) {
    regression(engine(format(config)).0)
    return
  }
  let process = if matches.flags.get_or_default("type-chars", false) {
    let client = if matches.flags.get_or_default("fcitx5", false) {
      Client::connect(Fcitx5, @unix.required_env("DBUS_SESSION_BUS_ADDRESS"))
    } else {
      Client::connect(IBus, @unix.required_env("IBUS_ADDRESS"))
    }
    (left, raw) => client.type_line(left, raw)
  } else if matches.flags.get_or_default("candidates", false) {
    let (engine, plugins) = engine(format(config))
    (left, raw) => choices(engine, plugins, left, raw)
  } else if matches.flags.get_or_default("scores", false) {
    let engine = kurione(format(config))
    (left, raw) => scores(engine, left, raw)
  } else {
    let (engine, _) = engine(format(config))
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
  try engine.live({ left, symbols: @romaji.to_hiragana(raw), }) catch {
    EngineError(reason) => { text: "", errors: [reason], }
  } noraise {
    { text, .. } => { text, errors: [], }
  }
}

///|
fn scores(
  engine : @engine_kurione.Kurione,
  left : String,
  raw : String,
) -> Output {
  try engine.debug_scores({ left, symbols: @romaji.to_hiragana(raw), }) catch {
    EngineError(reason) => { text: "", errors: [reason], }
  } noraise {
    rows =>
      {
        text: rows
        .map(row => {
          let (text, point, cost) = row
          "\{text}\t\{point.map_or("", p => p.to_string())}\t\{cost}"
        })
        .join(" | "),
        errors: [],
      }
  }
}

///|
/// 打鍵してから表示できる文字列すべて。空白は Shift+Space として打つ。
fn choices(
  engine : &@engine.Engine,
  plugins : Array[&@plugins.Plugin],
  left : String,
  raw : String,
) -> Output {
  let session = @session.Session::new(engine, plugins)
  let texts = []
  let errors = []
  let show = (effects : Array[@session.Effect]) => {
    for effect in effects {
      match effect {
        Candidates(Some({ candidates: { first, rest, }, index: Some(0), })) =>
          texts.append([first, ..rest].map(c => c.text))
        Preedit(Some({ text, .. })) => texts.push(text)
        Message(Some(reason)) => errors.push(reason)
        _ => ()
      }
    }
  }
  let press = (key : @key.Key, shift : Bool) => {
    session.handle(
      Key({ key, modifiers: { shift, control: false, other: false, }, }),
    )
  }
  ignore(session.handle(Surrounding(left~, right="")))
  for c in raw {
    ignore(if c == ' ' { press(Space, true) } else { press(Char(c), false) })
  }
  show(session.idle())
  // 英単語の後の Space は空白を入れる。空白の後の Space は、その空白を除いて変換する
  ignore(press(Space, true))
  show(press(Space, false))
  for n in 6..<=10 {
    show(press(F(n), false))
  }
  { text: texts.join("\t"), errors, }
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
fn format(path : String?) -> @config.Format raise {
  guard path is Some(path) else { return @config.Config::default().format }
  let ({ format, record, }, errors) = @config.Config::parse(
    @utf8.decode(@unix.read_file(path)),
  )
  guard errors is [] else { fail("\{path}: \{errors.join("、")}") }
  guard record is None else { fail("--config の record は使えない") }
  format
}

///|
fn kurione(format : @config.Format) -> @engine_kurione.Kurione raise {
  @engine_kurione.Kurione::load(
    dictionary=@dictionary.Dictionary::parse(
      @unix.read_file(@unix.required_env("MINOMO_DICTIONARY")),
    ),
    model=@unix.required_env("MINOMO_MODEL"),
    names=format.names,
  )
}

///|
fn engine(
  format : @config.Format,
) -> (&@engine.Engine, Array[&@plugins.Plugin]) raise {
  let engine : &@engine.Engine = kurione(format)
  let plugins = @enabled.plugins(format, is_english=text => {
    engine.is_english(text)
  })
  (@plugins.plug(engine, plugins), plugins)
}
