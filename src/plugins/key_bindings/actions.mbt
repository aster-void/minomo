///|
pub let delete_before_cursor : @plugins.KeyRule = KeyRule(_ => Some(DeleteBack))

///|
pub let commit : @plugins.KeyRule = KeyRule(_ => Some(Commit))

///|
pub let next_candidate : @plugins.KeyRule = KeyRule(event => {
  event.selection.map(s => Select(s.index.map_or(0, i => (i + 1) % s.count)))
})

///|
pub let previous_candidate : @plugins.KeyRule = KeyRule(event => {
  event.selection.map(s => {
    Select((s.index.unwrap_or(0) + s.count - 1) % s.count)
  })
})
