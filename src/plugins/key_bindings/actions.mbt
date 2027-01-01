///|
pub let delete_before_cursor : @plugins.KeyRule = KeyRule(_ => Some(DeleteBack))

///|
pub let commit : @plugins.KeyRule = KeyRule(_ => Some(Commit))

///|
pub let next_candidate : @plugins.KeyRule = KeyRule(_ => Some(Next))

///|
pub let previous_candidate : @plugins.KeyRule = KeyRule(_ => Some(Previous))
