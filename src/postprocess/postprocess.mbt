///|
/// 左文脈と変換結果から、変換結果への変換。上から順に適用する。
let stages : Array[(String, String) -> String] = [space_scripts, space_units]

///|
/// エンジンの変換結果に `stages` を適用し、表示・確定する文字列を作る。
pub fn postprocess(left : String, text : String) -> String {
  stages.fold(init=text, (text, stage) => stage(left, text))
}
