///|
/// ローマ字を含む記号列から、ローマ字を含む記号列への変換。上から順に適用する。
let stages : Array[(String) -> String] = [ligature, punctuation]

///|
/// 打鍵を初期値として `stages` を適用し、エンジンに渡す記号列を作る。
pub fn preprocess(raw : String) -> String {
  stages.fold(init=raw, (symbols, stage) => stage(symbols))
}
