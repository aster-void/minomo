///|
/// 開発用。`--scores` が、zenz に採点させた候補と点・ラティスコストを点の高い順に、採点しなかった候補を後ろに返す。
pub fn Kurione::debug_scores(
  self : Kurione,
  input : @engine.Input,
) -> Array[(String, Double?, Int32)] raise @engine.EngineError {
  let { ranked, .. } = self.rank(input, unfinished=true)
  let rows : Array[(String, Double?, Int32)] = []
  for entry in ranked.scored {
    let (point, path) = entry
    rows.push((path.text, Some(point), path.cost))
  }
  for path in ranked.rest {
    rows.push((path.text, None, path.cost))
  }
  rows
}
