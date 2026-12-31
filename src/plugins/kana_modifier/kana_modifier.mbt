///|
/// フリック入力の「゛゜小」。直前に打ったかなを、濁音・半濁音・小書きのかなに替える (は → ば → ぱ → は)。
pub let modify : @plugins.KeyRule = KeyRule(event => {
  let last = event.raw.bind(raw => raw.iter().last()).unwrap_or('゛')
  Some(ReplaceLast(next(last)))
})

///|
/// フリック入力の「゛゜小」の右フリック。直前のかなを半濁音にする (は・ば → ぱ)。半濁音が無いかなは、そのまま
pub let semivoice : @plugins.KeyRule = KeyRule(event => {
  let last = event.raw.bind(raw => raw.iter().last()).unwrap_or('゜')
  Some(ReplaceLast(semivoiced(last)))
})

///|
fn semivoiced(c : Char) -> Char {
  for cycle in @romaji.modifier_cycles {
    let chars = cycle.to_array()
    if chars.contains(c) &&
      chars is [_, _, 'ぱ' | 'ぴ' | 'ぷ' | 'ぺ' | 'ぽ' as last] {
      return last
    }
  }
  c
}

///|
/// 替えるものが無ければ `c`
fn next(c : Char) -> Char {
  for cycle in @romaji.modifier_cycles {
    let chars = cycle.to_array()
    if chars.search(c) is Some(i) {
      return chars[(i + 1) % chars.length()]
    }
  }
  c
}
