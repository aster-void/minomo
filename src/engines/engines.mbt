///|
/// 設定で選んだエンジンを読み込む。辞書とモデルのパスは、環境変数 `MINOMO_DICTIONARY`・`MINOMO_MODEL` で受け取る。
pub fn load(ctx : @ctx.Ctx) -> &@engine.Engine raise {
  let model = ctx.required_env("MINOMO_MODEL")
  match ctx.config.engine {
    Kurione =>
      @engine_kurione.Kurione::load(
        dictionary=dictionary(ctx),
        model~,
        names=ctx.config.format.names,
      )
      as &@engine.Engine
    PlainZenz => @engine_plain_zenz.PlainZenz::load(model~) as &@engine.Engine
  }
}

///|
fn dictionary(ctx : @ctx.Ctx) -> @dictionary.Dictionary raise {
  let path = ctx.required_env("MINOMO_DICTIONARY")
  guard (ctx.platform.read)(path) is Some(bytes) else {
    fail("辞書のファイルが無い: \{path}")
  }
  @dictionary.Dictionary::parse(bytes) catch {
    _ => fail("辞書のファイルが壊れている: \{path}")
  }
}
