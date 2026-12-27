///|
/// 変換エンジンへの入力。`raw` は打鍵そのまま (`kyouha`) で、ローマ字の解釈や日英分割はエンジンの責務。
/// `left` はアプリから取得した左文脈の全文で、切り詰めもエンジンの責務。アプリが左文脈を提供しなければ空文字列になる。
#derive(Eq, Debug)
pub(all) struct Input {
  left : String
  raw : String
}

///|
/// `convert` の結果。空にならないことを型で保証する。
#derive(Eq, Debug)
pub(all) struct Candidates {
  first : String
  rest : Array[String]
}

///|
pub fn Candidates::length(self : Candidates) -> Int32 {
  1 + self.rest.length()
}

///|
/// `index` は `[0, length)`。範囲外は呼び出し側のバグなので abort する。
pub fn Candidates::at(self : Candidates, index : Int32) -> String {
  if index == 0 {
    self.first
  } else {
    self.rest[index - 1]
  }
}

///|
#derive(Eq, Debug)
pub(all) suberror EngineError {
  EngineError(String)
}

///|
pub(open) trait Engine {
  /// 打鍵のたびに呼ばれるライブ変換。
  fn live(Self, Input) -> String raise EngineError
  /// 変換キーで呼ばれる。
  fn convert(Self, Input) -> Candidates raise EngineError
  /// `output` が確定された後に呼ばれる。
  fn accepted(Self, Input, output : String) -> Unit raise EngineError
}
