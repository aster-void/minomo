///|
/// 公開先。メソッドとシグナルの形は共通で、名前と宛先だけが違う。
pub(all) enum Bus {
  /// セッションバス。fcitx5 のアドオンが接続する
  Session
  /// ibus-daemon のバス
  IBus
}

///|
fn Bus::name(self : Bus) -> String {
  match self {
    Session => "io.github.aster_void.Minomo1"
    IBus => "org.freedesktop.IBus.Minomo"
  }
}

///|
fn Bus::interface_prefix(self : Bus) -> String {
  match self {
    Session => "io.github.aster_void.Minomo1"
    IBus => "org.freedesktop.IBus"
  }
}

///|
/// `Event` にして渡した呼び出しへの、まだ送っていない応答
priv struct Call {
  sender : String
  serial : Int32
  /// ProcessKeyEvent は、キーを処理したかどうかを返す
  is_key : Bool
}

///|
/// PROTOCOL.md のプロトコルで通信する。入力欄は、D-Bus のオブジェクトのパスで区別する。
struct DBus {
  conn : @moondbus.Connection
  bus : Bus
  /// 入力欄のパスごとの、CreateEngine の呼び出し元
  clients : Map[String, String]
  /// 入力欄のパスごとの、表示中のページの先頭の候補の番号。IBus の候補ウィンドウは、クリックした候補の番号を、ページの中で数えて送る
  page_starts : Map[String, Int32]
  mut created : Int32
  mut serial : Int32
  mut call : Call?
}

///|
/// RequestName の番号。1 は Hello が使う
const REQUEST_NAME_SERIAL : Int32 = 2

///|
pub fn DBus::connect(
  bus : Bus,
  address~ : String,
) -> DBus raise @connection.ConnectionError {
  let conn = check(
    @moondbus.connect_address(address),
    "D-Bus に接続できない",
  )
  ignore(check(@moondbus.hello(conn), "Hello に失敗した"))
  let self = {
    conn,
    bus,
    clients: Map([]),
    page_starts: Map([]),
    created: 0,
    serial: REQUEST_NAME_SERIAL + 1,
    call: None,
  }
  // D-Bus が Minomo を起動したときは、応答の前に CreateEngine が届くことがある。応答は receive で確認する
  let e = @moondbus.Encoder::new()
  e.string(bus.name())
  e.u32(4) // DBUS_NAME_FLAG_DO_NOT_QUEUE
  self.write(
    @moondbus.build_method_call(
      "org.freedesktop.DBus",
      "/org/freedesktop/DBus",
      "org.freedesktop.DBus",
      "RequestName",
      e.finish(),
      "su",
      REQUEST_NAME_SERIAL,
    ),
  )
  self
}

///|
fn[T] check(
  result : Result[T, Int32],
  message : String,
) -> T raise @connection.ConnectionError {
  match result {
    Ok(value) => value
    Err(errno) => raise ConnectionError("\{message} (errno \{errno})")
  }
}

///|
fn DBus::next_serial(self : DBus) -> Int32 {
  let serial = self.serial
  self.serial += 1
  serial
}

///|
fn DBus::write(
  self : DBus,
  message : Bytes,
) -> Unit raise @connection.ConnectionError {
  ignore(check(@moondbus.send_raw(self.conn, message), "送信に失敗した"))
}

///|
priv enum Reply {
  Empty
  Value(String, (@moondbus.Encoder) -> Unit)
  /// org.freedesktop.DBus.Error の後の名前と、説明
  Error(String, String)
}

///|
fn DBus::reply(
  self : DBus,
  sender : String,
  call : Int32,
  reply : Reply,
) -> Unit raise @connection.ConnectionError {
  let serial = self.next_serial()
  self.write(
    match reply {
      Empty => @moondbus.build_method_return(sender, call, b"", "", serial)
      Value(signature, write) => {
        let e = @moondbus.Encoder::new()
        write(e)
        @moondbus.build_method_return(
          sender,
          call,
          e.finish(),
          signature,
          serial,
        )
      }
      Error(name, message) =>
        @moondbus.build_error(
          sender,
          call,
          "org.freedesktop.DBus.Error.\{name}",
          message,
          serial,
        )
    },
  )
}

///|
/// メソッドの呼び出しの処理
priv enum Dispatched {
  /// すぐに応答する
  Reply(Reply)
  /// 応答してから渡す
  Notify(Reply, @connection.Incoming)
  /// `send` で応答する
  Event(@session.Event)
}

///|
pub impl @connection.Connection for DBus with fn has_pending(self) {
  self.conn.wait_readable(0)
}

///|
pub impl @connection.Connection for DBus with fn receive(self) {
  for ;; {
    match @moondbus.recv_message(self.conn) {
      Ok(raw) => if self.read(raw) is Some(incoming) { return incoming }
      // 0 は切断
      Err(0) => return Disconnected
      Err(errno) =>
        raise ConnectionError("受信に失敗した (errno \{errno})")
    }
  }
}

///|
/// 受け取ったメッセージを処理する。`Session` に関係しなければ、応答して None を返す。
fn DBus::read(
  self : DBus,
  raw : Bytes,
) -> @connection.Incoming? raise @connection.ConnectionError {
  guard @moondbus.parse_message(raw) is Some(message) else {
    raise ConnectionError("D-Bus メッセージが壊れている")
  }
  let fields = @moondbus.parse_header_fields(raw)
  match message.msg_type {
    // METHOD_CALL
    1 => ()
    // METHOD_RETURN。Minomo が呼び出すのは RequestName だけ
    2 => {
      guard message.body[0] == 1 else {
        raise ConnectionError(
          "\{self.bus.name()} は別のプロセスが使っている",
        )
      }
      return None
    }
    // ERROR。送ったシグナルに対するものも届く
    3 => {
      guard fields.reply_serial != Some(REQUEST_NAME_SERIAL) else {
        raise ConnectionError("\{self.bus.name()} を使えない")
      }
      return None
    }
    // NameAcquired など
    _ => return None
  }
  let sender = fields.sender.unwrap_or("")
  let iface = fields.interface.unwrap_or("")
  let name = fields.member.unwrap_or("")
  let path = fields.path.unwrap_or("")
  let dispatched = self.dispatch(
    sender,
    path,
    iface,
    name,
    @moondbus.Decoder::new(message.body),
  ) catch {
    // 理由には、届いた値が入る。NUL を含む文字列を送ると、D-Bus に切断される
    @moondbus.DecodeError::DecodeError(_) =>
      Reply(Error("InvalidArgs", "\{iface}.\{name}"))
    _ => panic()
  }
  // NO_REPLY_EXPECTED
  let expects_reply = (raw[2].to_int() & 1) == 0
  let respond = (reply : Reply) => {
    if expects_reply {
      self.reply(sender, message.serial, reply)
    }
  }
  match dispatched {
    Reply(reply) => {
      respond(reply)
      None
    }
    Notify(reply, incoming) => {
      respond(reply)
      Some(incoming)
    }
    Event(event) => {
      if expects_reply {
        self.call = Some({
          sender,
          serial: message.serial,
          is_key: event is Key(_),
        })
      }
      Some(Event(path, event))
    }
  }
}

///|
fn DBus::dispatch(
  self : DBus,
  sender : String,
  path : String,
  iface : String,
  name : String,
  args : @moondbus.Decoder,
) -> Dispatched raise {
  let unknown : Dispatched = Reply(
    Error("UnknownMethod", "\{path} \{iface}.\{name}"),
  )
  let iface = match iface.strip_prefix(self.bus.interface_prefix()) {
    Some(suffix) => suffix.to_owned()
    None => iface
  }
  if (iface, name) is (".Factory", "CreateEngine") {
    self.created += 1
    let path = "/\{self.bus.interface_prefix().replace_all(old=".", new="/")}/Engine/\{self.created}"
    self.clients[path] = sender
    return Notify(Value("o", e => e.string(path)), Opened(path))
  }
  guard self.clients.contains(path) else { return unknown }
  match (iface, name) {
    (".Engine", "ProcessKeyEvent") => {
      let keysym = args.u32()
      ignore(args.u32()) // keycode
      match read_press(keysym, args.u32()) {
        Some(press) => Event(Key(press))
        None => Reply(Value("b", e => e.bool(false)))
      }
    }
    (".Engine", "SetSurroundingText") => {
      let (left, right) = read_surrounding(args)
      Event(Surrounding(left~, right~))
    }
    // IBUS_CAP_SURROUNDING_TEXT。ibus-daemon は、前回と同じ SetSurroundingText を、アプリを移っても送らない
    (".Engine", "SetCapabilities") =>
      Event(SupportsSurrounding((args.u32() & (1 << 5)) != 0))
    // 未確定の文字列は、クライアントが確定する (PREEDIT_COMMIT)
    (".Engine", "FocusOut") | (".Engine", "Reset") | (".Engine", "Disable") =>
      Event(Reset)
    (".Engine", "FocusIn")
    | (".Engine", "Enable")
    | (".Engine", "SetCursorLocation")
    | (".Engine", "PropertyActivate")
    | (".Engine", "PropertyShow")
    | (".Engine", "PropertyHide")
    | (".Engine", "PageUp")
    | (".Engine", "PageDown")
    | (".Engine", "CursorUp")
    | (".Engine", "CursorDown") => Reply(Empty)
    (".Engine", "CandidateClicked") => {
      let index = args.u32()
      let start = match self.bus {
        Session => 0
        IBus => self.page_starts.get(path).unwrap_or(0)
      }
      Event(Command(Select(start + index)))
    }
    (".Service", "Destroy") => {
      self.clients.remove(path)
      self.page_starts.remove(path)
      Notify(Empty, Closed(path))
    }
    ("org.freedesktop.DBus.Properties", "Get") => {
      ignore(args.string()) // interface
      match args.string() {
        "FocusId" => Reply(Value("v", e => e.variant_bool(false)))
        // フォーカス時に左文脈を送らせる
        "ActiveSurroundingText" => Reply(Value("v", e => e.variant_bool(true)))
        _ => unknown
      }
    }
    ("org.freedesktop.DBus.Properties", "Set") => {
      ignore(args.string()) // interface
      guard args.string() == "ContentType" && args.signature() == "(uu)" else {
        return unknown
      }
      args.align(8)
      // IBUS_INPUT_PURPOSE_PASSWORD, IBUS_INPUT_PURPOSE_PIN
      Event(Secret(args.u32() is (8 | 9)))
    }
    _ => unknown
  }
}

///|
/// 確定と表示のシグナルを、応答より先に送る。クライアントは、応答を受け取るとキーをアプリに渡す。
pub impl @connection.Connection for DBus with fn send(self, path, effects) {
  let mut handled = true
  if self.clients.get(path) is Some(client) {
    for effect in effects {
      match effect {
        Commit(text) =>
          self.emit(client, path, "CommitText", "v", e => write_text(e, text))
        Preedit(preedit) => self.show_preedit(client, path, preedit)
        Candidates(selected) => self.show_candidates(client, path, selected)
        Message(message) => self.show_message(client, path, message)
        PassKey => handled = false
      }
    }
  }
  if self.call is Some({ sender, serial, is_key, }) {
    self.call = None
    self.reply(
      sender,
      serial,
      if is_key {
        Value("b", e => e.bool(handled))
      } else {
        Empty
      },
    )
  }
}

///|
fn DBus::show_preedit(
  self : DBus,
  client : String,
  path : String,
  preedit : @session.Preedit?,
) -> Unit raise @connection.ConnectionError {
  let (text, underline) = match preedit {
    None => ("", 0)
    Some({ text, converted: false, }) => (text, 1) // IBUS_ATTR_UNDERLINE_SINGLE
    Some({ text, converted: true, }) => (text, 2) // IBUS_ATTR_UNDERLINE_DOUBLE
  }
  self.emit(client, path, "UpdatePreeditText", "vubu", e => {
    write_text(e, text, underline~)
    e.u32(text.char_length())
    e.bool(preedit is Some(_))
    e.u32(1) // PREEDIT_COMMIT
  })
}

///|
fn DBus::show_candidates(
  self : DBus,
  client : String,
  path : String,
  selected : @session.Selected?,
) -> Unit raise @connection.ConnectionError {
  let { candidates, index, } = selected.unwrap_or({
    candidates: @engine.Candidates::plain("", []),
    index: None,
  })
  self.page_starts[path] = index.unwrap_or(0) / PAGE_SIZE * PAGE_SIZE
  self.emit(client, path, "UpdateLookupTable", "vb", e => {
    write_candidates(e, candidates, index)
    e.bool(selected is Some(_))
  })
}

///|
fn DBus::show_message(
  self : DBus,
  client : String,
  path : String,
  message : String?,
) -> Unit raise @connection.ConnectionError {
  self.emit(client, path, "UpdateAuxiliaryText", "vb", e => {
    write_text(e, message.map_or("", message => "minomo: \{message}"))
    e.bool(message is Some(_))
  })
}

///|
fn DBus::emit(
  self : DBus,
  client : String,
  path : String,
  name : String,
  signature : String,
  write : (@moondbus.Encoder) -> Unit,
) -> Unit raise @connection.ConnectionError {
  let e = @moondbus.Encoder::new()
  write(e)
  let destination = match self.bus {
    // ほかのプロセスに入力内容を配信しない
    Session => Some(client)
    // ibus-daemon は、宛先のあるシグナルを処理しない
    IBus => None
  }
  self.write(
    @moondbus.build_signal(
      path,
      "\{self.bus.interface_prefix()}.Engine",
      name,
      e.finish(),
      signature,
      self.next_serial(),
      destination?,
    ),
  )
}
