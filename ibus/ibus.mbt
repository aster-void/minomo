///|
const ENGINE : String = "org.freedesktop.IBus.Engine"

///|
const ENGINE_PATH : String = "/org/freedesktop/IBus/Engine/"

///|
#derive(Debug)
pub(all) suberror IBusError {
  IBusError(String)
}

///|
/// 入力コンテキスト 1 つ分の状態。IBus が CreateEngine するたびに作る。
priv struct Context {
  path : String
  mut state : @core.State
  mut left : String
  /// パスワード欄。全キーをアプリに渡し、エンジンを呼ばない。
  mut secret : Bool
  mut error_shown : Bool
}

///|
priv struct Server {
  conn : @dbus.Connection
  engine : &@engine.Engine
  contexts : Map[String, Context]
  mut created : Int32
  mut serial : Int32
  /// ライブ変換が必要かもしれないコンテキスト
  mut dirty : Context?
}

///|
/// 接続が切れるまで IBus の要求を処理する。`address` は `ibus address` の出力。
pub fn run(
  engine : &@engine.Engine,
  address~ : String,
  bus_name~ : String,
) -> Unit raise IBusError {
  let conn = check(@dbus.connect_address(address), "IBus に接続できない")
  ignore(check(@dbus.hello(conn), "Hello に失敗した"))
  let owner = check(
    @dbus.request_name(conn, bus_name, 0, 2),
    "RequestName に失敗した",
  )
  guard owner == 1 else {
    raise IBusError("\{bus_name} は別のプロセスが使っている")
  }
  let server = {
    conn,
    engine,
    contexts: Map([]),
    created: 0,
    serial: 3,
    dirty: None,
  }
  for ;; {
    // 未処理のメッセージが無いときだけライブ変換する
    if server.dirty is Some(context) && !conn.wait_readable(0) {
      server.dirty = None
      server.live(context)
      continue
    }
    match @dbus.recv_message(conn) {
      Ok(raw) => server.receive(raw)
      // 0 は切断 (ibus-daemon の終了)
      Err(0) => return
      Err(errno) => raise IBusError("受信に失敗した (errno \{errno})")
    }
  }
}

///|
fn[T] check(result : Result[T, Int32], message : String) -> T raise IBusError {
  match result {
    Ok(value) => value
    Err(errno) => raise IBusError("\{message} (errno \{errno})")
  }
}

///|
fn Server::next_serial(self : Server) -> Int32 {
  let serial = self.serial
  self.serial += 1
  serial
}

///|
fn Server::send(self : Server, message : Bytes) -> Unit raise IBusError {
  ignore(check(@dbus.send_raw(self.conn, message), "送信に失敗した"))
}

///|
priv enum Reply {
  Empty
  Value(String, (@dbus.Encoder) -> Unit)
  UnknownMethod
}

///|
fn Server::receive(self : Server, raw : Bytes) -> Unit raise IBusError {
  guard @dbus.parse_message(raw) is Some(message) else {
    raise IBusError("D-Bus メッセージが壊れている")
  }
  // METHOD_CALL 以外 (NameAcquired など)
  guard message.msg_type == 1 else { return }
  let fields = @dbus.parse_header_fields(raw)
  let sender = fields.sender.unwrap_or("")
  let iface = fields.interface.unwrap_or("")
  let name = fields.member.unwrap_or("")
  let path = fields.path.unwrap_or("")
  let reply = self.dispatch(path, iface, name, @dbus.Decoder::new(message.body)) catch {
    @dbus.DecodeError::DecodeError(reason) =>
      raise IBusError("\{iface}.\{name} の引数を読めない: \{reason}")
    IBusError::IBusError(reason) => raise IBusError(reason)
    _ => panic()
  }
  // NO_REPLY_EXPECTED
  if (raw[2].to_int() & 1) != 0 {
    return
  }
  let serial = self.next_serial()
  self.send(
    match reply {
      Empty =>
        @dbus.build_method_return(sender, message.serial, b"", "", serial)
      Value(signature, write) => {
        let e = @dbus.Encoder::new()
        write(e)
        @dbus.build_method_return(
          sender,
          message.serial,
          e.finish(),
          signature,
          serial,
        )
      }
      UnknownMethod =>
        @dbus.build_error(
          sender,
          message.serial,
          "org.freedesktop.DBus.Error.UnknownMethod",
          "\{path} \{iface}.\{name}",
          serial,
        )
    },
  )
}

///|
fn Server::dispatch(
  self : Server,
  path : String,
  iface : String,
  name : String,
  args : @dbus.Decoder,
) -> Reply raise {
  if (iface, name) is ("org.freedesktop.IBus.Factory", "CreateEngine") {
    self.created += 1
    let path = "\{ENGINE_PATH}\{self.created}"
    self.contexts[path] = {
      path,
      state: Empty,
      left: "",
      secret: false,
      error_shown: false,
    }
    return Value("o", e => e.string(path))
  }
  guard self.contexts.get(path) is Some(context) else { return UnknownMethod }
  match (iface, name) {
    (ENGINE, "ProcessKeyEvent") => {
      let keyval = args.u32()
      ignore(args.u32()) // keycode
      let handled = self.press(context, read_key(keyval, args.u32()))
      Value("b", e => e.bool(handled))
    }
    (ENGINE, "SetSurroundingText") => {
      context.left = read_left(args)
      self.dirty = Some(context)
      Empty
    }
    // preedit は IBUS_ENGINE_PREEDIT_COMMIT で送っているので、IBus が確定する
    (ENGINE, "FocusOut") | (ENGINE, "Reset") | (ENGINE, "Disable") => {
      context.state = Empty
      context.left = ""
      Empty
    }
    (ENGINE, "FocusIn")
    | (ENGINE, "Enable")
    | (ENGINE, "SetCapabilities")
    | (ENGINE, "SetCursorLocation")
    | (ENGINE, "PropertyActivate")
    | (ENGINE, "PropertyShow")
    | (ENGINE, "PropertyHide")
    | (ENGINE, "CandidateClicked")
    | (ENGINE, "PageUp")
    | (ENGINE, "PageDown")
    | (ENGINE, "CursorUp")
    | (ENGINE, "CursorDown") => Empty
    ("org.freedesktop.IBus.Service", "Destroy") => {
      self.contexts.remove(path)
      self.dirty = None
      Empty
    }
    ("org.freedesktop.DBus.Properties", "Get") => {
      ignore(args.string()) // interface
      match args.string() {
        "FocusId" => Value("v", e => e.variant_bool(false))
        // フォーカス時に左文脈を送らせる
        "ActiveSurroundingText" => Value("v", e => e.variant_bool(true))
        _ => UnknownMethod
      }
    }
    ("org.freedesktop.DBus.Properties", "Set") => {
      ignore(args.string()) // interface
      guard args.string() == "ContentType" && args.signature() == "(uu)" else {
        return UnknownMethod
      }
      args.align(8)
      // IBUS_INPUT_PURPOSE_PASSWORD, IBUS_INPUT_PURPOSE_PIN
      context.secret = args.u32() is (8 | 9)
      Empty
    }
    _ => UnknownMethod
  }
}

///|
fn Server::press(
  self : Server,
  context : Context,
  key : @core.Key?,
) -> Bool raise IBusError {
  guard key is Some(key) && !context.secret else { return false }
  let step = @core.handle(context.state, self.engine, context.left, key)
  if step.commit is Some(text) {
    self.emit(context, "CommitText", "v", e => write_text(e, text))
  }
  self.update(context, step.state, step.error)
  self.dirty = Some(context)
  step.handled
}

///|
fn Server::live(self : Server, context : Context) -> Unit raise IBusError {
  try @core.idle(context.state, self.engine, context.left) catch {
    error => self.update(context, context.state, Some(error))
  } noraise {
    state => self.update(context, state, None)
  }
}

///|
/// 状態を更新し、表示に差があれば送る。
fn Server::update(
  self : Server,
  context : Context,
  state : @core.State,
  error : @engine.EngineError?,
) -> Unit raise IBusError {
  let before = @core.view(context.state)
  let after = @core.view(state)
  context.state = state
  if before != after {
    let (text, underline) = match after {
      Hidden => ("", 0)
      Composing(text) => (text, 1) // IBUS_ATTR_UNDERLINE_SINGLE
      Converted(candidates, index~) => (candidates.at(index), 2) // IBUS_ATTR_UNDERLINE_DOUBLE
    }
    self.emit(context, "UpdatePreeditText", "vubu", e => {
      write_text(e, text, underline~)
      e.u32(text.char_length())
      e.bool(!(after is Hidden))
      e.u32(1) // IBUS_ENGINE_PREEDIT_COMMIT
    })
  }
  if error is Some(EngineError(reason)) {
    self.emit(context, "UpdateAuxiliaryText", "vb", e => {
      write_text(e, "mushin: \{reason}")
      e.bool(true)
    })
  } else if context.error_shown {
    self.emit(context, "UpdateAuxiliaryText", "vb", e => {
      write_text(e, "")
      e.bool(false)
    })
  }
  context.error_shown = error is Some(_)
}

///|
fn Server::emit(
  self : Server,
  context : Context,
  name : String,
  signature : String,
  write : (@dbus.Encoder) -> Unit,
) -> Unit raise IBusError {
  let e = @dbus.Encoder::new()
  write(e)
  self.send(
    @dbus.build_signal(
      context.path,
      ENGINE,
      name,
      e.finish(),
      signature,
      self.next_serial(),
    ),
  )
}
