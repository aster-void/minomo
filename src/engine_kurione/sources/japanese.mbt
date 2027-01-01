///|
/// 辞書の日本語の語
pub let japanese : @lattice.EdgeSource = EdgeSource(position => {
  position.japanese.force().edges.filter(edge => {
    !(edge.kind is Japanese && position.is_path_part(edge.end))
  })
})
