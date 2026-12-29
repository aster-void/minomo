///|
pub let delete_before_cursor : Action = replace_command(_ => Some(DeleteBack))

///|
pub let commit : Action = replace_command(_ => Some(Commit))

///|
pub let next_candidate : Action = replace_command(event => {
  event.selection.map(s => Select(s.index.map_or(0, i => (i + 1) % s.count)))
})

///|
pub let previous_candidate : Action = replace_command(event => {
  event.selection.map(s => {
    Select((s.index.unwrap_or(0) + s.count - 1) % s.count)
  })
})
