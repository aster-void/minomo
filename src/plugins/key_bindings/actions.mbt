///|
pub let delete_before_cursor : Action = _ => Some(Backspace)

///|
pub let commit : Action = _ => Some(Enter)

///|
pub let escape : Action = _ => Some(Escape)

///|
pub let next_candidate : Action = event => {
  event.selection.map(s => Select((s.index + 1) % s.count))
}

///|
pub let previous_candidate : Action = event => {
  event.selection.map(s => Select((s.index + s.count - 1) % s.count))
}
