///|
pub let delete_before_cursor : Action = replace_key(_ => Some(Backspace))

///|
pub let commit : Action = replace_key(_ => Some(Enter))

///|
pub let next_candidate : Action = replace_key(event => {
  event.selection.map(s => Select((s.index + 1) % s.count))
})

///|
pub let previous_candidate : Action = replace_key(event => {
  event.selection.map(s => Select((s.index + s.count - 1) % s.count))
})
