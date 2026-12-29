///|
/// OS を使わない接続。渡した通知を順に送り、指示を `sent` に記録する。
pub struct Headless {
  incoming : Array[@connection.Incoming]
  mut at : Int32
  /// 連続した通知の途中とみなす (`has_pending`) か。false なら、通知のたびにライブ変換する
  busy : Bool
  sent : Array[(@connection.ContextId, Array[@session.Effect])]
}

///|
pub fn Headless::new(
  incoming : Array[@connection.Incoming],
  busy~ : Bool = false,
) -> Headless {
  { incoming, at: 0, busy, sent: [], }
}

///|
pub impl @connection.Connection for Headless with fn receive(self) {
  guard self.incoming.get(self.at) is Some(incoming) else {
    return Disconnected
  }
  self.at += 1
  incoming
}

///|
pub impl @connection.Connection for Headless with fn send(self, id, effects) {
  self.sent.push((id, effects))
}

///|
pub impl @connection.Connection for Headless with fn has_pending(self) {
  self.busy && self.at < self.incoming.length()
}
