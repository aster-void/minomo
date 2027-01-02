///|
/// `libminomo.so` に埋め込んだ辞書。読み取り専用のページを指し、解放されない
extern "C" fn dictionary() -> Bytes = "minomo_jni_dictionary"

///|
/// プロセスを終了し、理由を logcat に出す。理由に打鍵を含めない
#borrow(reason)
extern "C" fn fatal(reason : String) -> Unit = "minomo_jni_fatal"

///|
/// 英字のキーで打った文字を英字のまま入力する。日本語は、かなのキーで打つ。
fn converters() -> Array[&@plugins.ConvertMiddleware] {
  [
    @literal_letters.typed_first,
    ..@enabled.convert_middlewares(@config.Config::default().format, before_ligatures=[
      @literal_letters.LiteralLetters::new(),
    ]),
  ]
}

///|
/// 戻らない。`moonbit_init` の後に、同じスレッドで呼ぶ。
#export_name("minomo_android_run")
pub fn run() -> Unit {
  try {
    let engine : &@engine.Engine = @engine_kurione.Kurione::load(
      dictionary=@dictionary.Dictionary::parse(dictionary()),
      // `android/src/main/cpp/jni.c` がパスを無視し、`libminomo.so` に埋め込んだモデルを読む
      model="",
      names=@config.Config::default().format.names,
    )
    let keys = @enabled.key_middlewares()
    let engine = @plugins.plug(engine, converters())
    @connection.run(@jni.Jni::{ }, open=() => {
      @session.Session::new(engine, keys)
    })
  } catch {
    error => fatal("minomo: \{Repr(error)}")
  }
}
