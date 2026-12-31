///|
/// 辞書の日本語の語
pub let japanese : @lattice.EdgeSource = @lattice.EdgeSource::in_chunk(position => {
  let { edges, read, .. } = position.japanese.force()
  let edges = edges.filter(edge => {
    !(edge.kind is Japanese && position.is_path_part(edge.end))
  })
  (edges, read)
})
