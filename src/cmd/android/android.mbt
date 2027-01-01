///|
/// `libminomo.so` に埋め込んだ辞書。読み取り専用のページを指し、解放されない
extern "C" fn dictionary() -> Bytes = "minomo_jni_dictionary"

///|
/// プロセスを終了し、理由を logcat に出す。理由に打鍵を含めない
#borrow(reason)
extern "C" fn fatal(reason : String) -> Unit = "minomo_jni_fatal"

///|
/// 英字のキーで打った文字を英字のまま入力する。日本語は、かなのキーで打つ。
fn plugins(is_english~ : (String) -> Bool) -> Array[&@plugins.Plugin] {
  [
    @literal_letters.insert_space,
    @literal_letters.TypedFirst::{ },
    ..@enabled.plugins(@config.Config::default().format, is_english~, before_ligatures=[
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
    let plugins = plugins(is_english=word => engine.is_english(word))
    let engine = @plugins.plug(engine, plugins)
    @connection.run(@jni.Jni::{ }, open=() => {
      @session.Session::new(engine, plugins, always_lists=true)
    })
  } catch {
    error => fatal("minomo: \{Repr(error)}")
  }
}
