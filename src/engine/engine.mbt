///|
/// 変換エンジンへの入力。`symbols` は、打鍵をプラグインで加工した記号列 (`kyouha`・`migi→hidari`) で、ローマ字の解釈や日英分割はエンジンの責務。
/// 空白は、打鍵にある空白で、変換結果にも残す。
/// `left` はアプリから取得した左文脈の全文で、切り詰めもエンジンの責務。アプリが左文脈を提供しなければ空文字列になる。
#derive(Eq, Debug)
pub(all) struct Input {
  left : String
  symbols : String
}

///|
/// 変換の候補。`description` は、見た目で区別できない記号の名前などで、確定する文字列には含めない。
#derive(Eq, Debug)
pub(all) struct Candidate {
  text : String
  description : String?
}

///|
/// 説明の無い候補
pub fn Candidate::plain(text : String) -> Candidate {
  { text, description: None, }
}

///|
/// `convert` の結果。空にならないことを型で保証する。
#derive(Eq, Debug)
pub(all) struct Candidates {
  first : Candidate
  rest : Array[Candidate]
}

///|
/// 説明の無い候補だけの `Candidates`
pub fn Candidates::plain(first : String, rest : Array[String]) -> Candidates {
  { first: Candidate::plain(first), rest: rest.map(Candidate::plain), }
}

///|
pub fn Candidates::length(self : Candidates) -> Int32 {
  1 + self.rest.length()
}

///|
/// 位置 `at` (0 が先頭。候補の数より大きければ末尾) に加える。
/// 同じ文字列の候補は、最も前のものだけを残し、説明が無ければ後ろのものの説明を付ける。
pub fn Candidates::insert(
  self : Candidates,
  at : Int32,
  added : ArrayView[Candidate],
) -> Candidates {
  let known = [self.first, ..self.rest]
  let at = @cmp.minimum(at, known.length())
  let unique : Map[String, Candidate] = Map([])
  for candidate in [..known[:at], ..added, ..known[at:]] {
    if unique.get(candidate.text) is (None | Some({ description: None, .. })) {
      unique[candidate.text] = candidate
    }
  }
  let candidates = unique.values().to_array()
  { first: candidates[0], rest: candidates[1:].to_owned(), }
}

///|
/// 末尾に加える。同じ文字列の候補の扱いは `insert` と同じ
pub fn Candidates::append(
  self : Candidates,
  added : ArrayView[Candidate],
) -> Candidates {
  self.insert(self.length(), added)
}

///|
pub fn Candidates::contains(self : Candidates, text : String) -> Bool {
  self.first.text == text || self.rest.any(c => c.text == text)
}

///|
/// `index` は `[0, length)`。範囲外は呼び出し側のバグなので abort する。
pub fn Candidates::at(self : Candidates, index : Int32) -> Candidate {
  if index == 0 {
    self.first
  } else {
    self.rest[index - 1]
  }
}

///|
/// ライブ変換の結果
#derive(Eq, Debug)
pub(all) struct Live {
  text : String
  /// 日本語をかな、英単語を英字のままにした `text` の読み
  reading : String
  /// `symbols` を、かな 1 つ (`kyo`・`nn`)・英字 1 文字・記号 1 つの単位に区切る位置 (文字数)。昇順で、最後は `symbols` の長さ。
  ends : Array[Int32]
  /// `text` のほかの変換。`convert` の候補のうち、`text` を選ぶまでに求めたもの。良い順に並ぶ
  others : Array[Candidate]
  /// 打鍵の続きの予測。良い順に並ぶ
  suggestions : Array[Candidate]
}

///|
#derive(Eq, Debug)
pub(all) suberror EngineError {
  EngineError(String)
}

///|
pub(open) trait Engine {
  /// 打鍵のたびに呼ばれるライブ変換。
  fn live(Self, Input) -> Live raise EngineError
  /// 変換キーで呼ばれる。打鍵のままの候補は `core` が、記号の名前などによる候補はプラグインが加える。
  fn convert(Self, Input) -> Candidates raise EngineError
  /// 空白を含まない ASCII の文字列が、英単語・数字・記号だけか。既定の実装は、すべて英単語とみなす。
  fn is_english(Self, String) -> Bool = _
}

///|
impl Engine with fn is_english(_, _) {
  true
}
