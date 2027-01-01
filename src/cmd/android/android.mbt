///|
/// `libminomo.so` に埋め込んだ辞書。読み取り専用のページを指し、解放されない
extern "C" fn dictionary() -> Bytes = "minomo_jni_dictionary"

///|
/// プロセスを終了し、理由を logcat に出す。理由に打鍵を含めない
#borrow(reason)
extern "C" fn fatal(reason : String) -> Unit = "minomo_jni_fatal"

///|
/// ファイルを使わない。モデルは `libminomo.so` に埋め込んだものだけがあり、`android/src/main/cpp/jni.c` がパスを無視して読む。
fn platform() -> @ctx.Platform {
  {
    env: name => {
      match name {
        "MINOMO_DICTIONARY" | "MINOMO_MODEL" => Some("embedded")
        _ => None
      }
    },
    now: @env.now,
    read: _ => Some(dictionary()),
    append: (_, _) => false,
  }
}

///|
/// 英字のキーで打った文字を英字のまま入力する。日本語は、かなのキーで打つ。
fn plugins(
  ctx : @ctx.Ctx,
  is_english~ : (String) -> Bool,
) -> Array[&@plugins.Plugin] {
  [
    @literal_letters.insert_space,
    @literal_letters.TypedFirst::{ },
    ..@enabled.plugins(ctx, is_english~, before_ligatures=[
      @literal_letters.LiteralLetters::new(),
    ]),
  ]
}

///|
/// 戻らない。`moonbit_init` の後に、同じスレッドで呼ぶ。
#export_name("minomo_android_run")
pub fn run() -> Unit {
  try {
    let ctx = @ctx.Ctx::load(platform())
    let engine : &@engine.Engine = @engines.load(ctx)
    let plugins = plugins(ctx, is_english=word => engine.is_english(word))
    let engine = @plugins.plug(engine, plugins)
    @connection.run(@jni.Jni::{ }, open=() => {
      @session.Session::new(engine, plugins, always_lists=true)
    })
  } catch {
    error => fatal("minomo: \{Repr(error)}")
  }
}
