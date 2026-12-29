///|
#derive(Debug)
pub(all) suberror ServerError {
  ServerError(String)
}

///|
/// 公開先。メソッドとシグナルの形は共通で、名前だけが違う。
pub(all) enum Bus {
  /// セッションバス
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
/// 入力コンテキスト 1 つ分の状態。CreateEngine のたびに作る。
priv struct Context {
  path : String
  /// CreateEngine の呼び出し元
  client : String
  mut state : @core.State
  mut left : String
  /// パスワード欄。全キーをアプリに渡し、エンジンを呼ばない。
  mut secret : Bool
  /// 表示中の補助テキスト。表示していなければ空文字列
  mut auxiliary : String
}

///|
priv struct Server {
  conn : @dbus.Connection
  engine : &@engine.Engine
  plugins : Array[&@plugins.Plugin]
  bus : Bus
  contexts : Map[String, Context]
  mut created : Int32
  mut serial : Int32
  /// ライブ変換が必要かもしれないコンテキスト
  mut dirty : Context?
  /// 入力中に、ほかに表示する補助テキストが無ければ表示する
  notice : String?
}

///|
/// 接続が切れるまで、PROTOCOL.md のプロトコルで要求を処理する。
pub fn run(
  ctx : @ctx.Ctx,
  engine : &@engine.Engine,
  plugins : Array[&@plugins.Plugin],
  bus : Bus,
  address~ : String,
) -> Unit raise ServerError {
  let conn = check(
    @dbus.connect_address(address),
    "D-Bus に接続できない",
  )
  ignore(check(@dbus.hello(conn), "Hello に失敗した"))
  let server = {
    conn,
    engine: @plugins.plug(engine, plugins),
    plugins,
    bus,
    contexts: Map([]),
    created: 0,
    serial: 2,
    dirty: None,
    notice: ctx.config_error,
  }
  // D-Bus が Minomo を起動したときは、応答の前に CreateEngine が届くことがある。応答は receive で確認する
  let e = @dbus.Encoder::new()
  e.string(bus.name())
  e.u32(4) // DBUS_NAME_FLAG_DO_NOT_QUEUE
  server.send(
    @dbus.build_method_call(
      "org.freedesktop.DBus",
      "/org/freedesktop/DBus",
      "org.freedesktop.DBus",
      "RequestName",
      e.finish(),
      "su",
      server.next_serial(),
    ),
  )
  for ;; {
    // 未処理のメッセージが無いときだけライブ変換する
    if server.dirty is Some(context) && !conn.wait_readable(0) {
      server.dirty = None
      server.live(context)
      continue
    }
    match @dbus.recv_message(conn) {
      Ok(raw) => server.receive(raw)
      // 0 は切断
      Err(0) => return
      Err(errno) => raise ServerError("受信に失敗した (errno \{errno})")
    }
  }
}

///|
fn[T] check(result : Result[T, Int32], message : String) -> T raise ServerError {
  match result {
    Ok(value) => value
    Err(errno) => raise ServerError("\{message} (errno \{errno})")
  }
}

///|
fn Server::next_serial(self : Server) -> Int32 {
  let serial = self.serial
  self.serial += 1
  serial
}

///|
fn Server::send(self : Server, message : Bytes) -> Unit raise ServerError {
  ignore(check(@dbus.send_raw(self.conn, message), "送信に失敗した"))
}

///|
priv enum Reply {
  Empty
  Value(String, (@dbus.Encoder) -> Unit)
  UnknownMethod
}

///|
fn Server::receive(self : Server, raw : Bytes) -> Unit raise ServerError {
  guard @dbus.parse_message(raw) is Some(message) else {
    raise ServerError("D-Bus メッセージが壊れている")
  }
  match message.msg_type {
    // METHOD_CALL
    1 => ()
    // METHOD_RETURN。Minomo が呼び出すのは RequestName だけ
    2 => {
      guard message.body[0] == 1 else {
        raise ServerError(
          "\{self.bus.name()} は別のプロセスが使っている",
        )
      }
      return
    }
    // NameAcquired など
    _ => return
  }
  let fields = @dbus.parse_header_fields(raw)
  let sender = fields.sender.unwrap_or("")
  let iface = fields.interface.unwrap_or("")
  let name = fields.member.unwrap_or("")
  let path = fields.path.unwrap_or("")
  let reply = self.dispatch(
    sender,
    path,
    iface,
    name,
    @dbus.Decoder::new(message.body),
  ) catch {
    @dbus.DecodeError::DecodeError(reason) =>
      raise ServerError("\{iface}.\{name} の引数を読めない: \{reason}")
    ServerError::ServerError(reason) => raise ServerError(reason)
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
  sender : String,
  path : String,
  iface : String,
  name : String,
  args : @dbus.Decoder,
) -> Reply raise {
  let iface = match iface.strip_prefix(self.bus.interface_prefix()) {
    Some(suffix) => suffix.to_owned()
    None => iface
  }
  if (iface, name) is (".Factory", "CreateEngine") {
    self.created += 1
    let path = "/\{self.bus.interface_prefix().replace_all(old=".", new="/")}/Engine/\{self.created}"
    self.contexts[path] = {
      path,
      client: sender,
      state: Empty,
      left: "",
      secret: false,
      auxiliary: "",
    }
    return Value("o", e => e.string(path))
  }
  guard self.contexts.get(path) is Some(context) else { return UnknownMethod }
  match (iface, name) {
    (".Engine", "ProcessKeyEvent") => {
      let keyval = args.u32()
      ignore(args.u32()) // keycode
      let handled = self.press(context, keyval, args.u32())
      Value("b", e => e.bool(handled))
    }
    (".Engine", "SetSurroundingText") => {
      context.left = read_left(args)
      self.dirty = Some(context)
      Empty
    }
    // 未確定の文字列は、クライアントが確定する (PREEDIT_COMMIT)
    (".Engine", "FocusOut") | (".Engine", "Reset") | (".Engine", "Disable") => {
      self.update_candidates(context, Empty)
      self.update_auxiliary(context, "")
      context.state = Empty
      context.left = ""
      Empty
    }
    (".Engine", "FocusIn")
    | (".Engine", "Enable")
    | (".Engine", "SetCapabilities")
    | (".Engine", "SetCursorLocation")
    | (".Engine", "PropertyActivate")
    | (".Engine", "PropertyShow")
    | (".Engine", "PropertyHide")
    | (".Engine", "PageUp")
    | (".Engine", "PageDown")
    | (".Engine", "CursorUp")
    | (".Engine", "CursorDown") => Empty
    // 番号は、表示中のページの中で数える。候補は 1 ページにすべて表示している
    (".Engine", "CandidateClicked") => {
      let step = @core.handle(
        context.state,
        self.engine,
        context.left,
        Select(args.u32()),
      )
      self.update(context, step.state, step.error)
      Empty
    }
    (".Service", "Destroy") => {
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
  keyval : Int32,
  modifiers : Int32,
) -> Bool raise ServerError {
  guard read_key(keyval, modifiers) is Some(key) && !context.secret else {
    return false
  }
  let core : (@plugins.KeyEvent) -> @core.Step raise @engine.EngineError = event => {
    @core.handle(context.state, self.engine, context.left, event.key)
  }
  // 先頭の要素を最も外側にする
  let handler = self.plugins.rev_fold(init=core, (next, plugin) => {
    event => plugin.on_key(event, next~)
  })
  let step = handler({
    keyval,
    modifiers,
    key,
    raw: context.state.raw(),
    selection: candidates(context.state).map(c => {
      index: c.1,
      count: c.0.length(),
    }),
    reading: symbols => self.engine.reading({ left: context.left, symbols, }),
  }) catch {
    error =>
      { state: context.state, handled: true, commit: None, error: Some(error), }
  }
  if step.commit is Some(text) {
    self.emit(context, "CommitText", "v", e => write_text(e, text))
  }
  self.update(context, step.state, step.error)
  self.dirty = Some(context)
  step.handled
}

///|
fn Server::live(self : Server, context : Context) -> Unit raise ServerError {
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
) -> Unit raise ServerError {
  let before = @core.view(context.state)
  let after = @core.view(state)
  self.update_candidates(context, state)
  context.state = state
  if before != after {
    let (text, underline) = match after {
      Hidden => ("", 0)
      Composing(text) => (text, 1) // IBUS_ATTR_UNDERLINE_SINGLE
      Converted(candidates, index~) => (candidates.at(index).text, 2) // IBUS_ATTR_UNDERLINE_DOUBLE
    }
    self.emit(context, "UpdatePreeditText", "vubu", e => {
      write_text(e, text, underline~)
      e.u32(text.char_length())
      e.bool(!(after is Hidden))
      e.u32(1) // PREEDIT_COMMIT
    })
  }
  let text = match (error, self.bus, after) {
    (Some(EngineError(reason)), _, _) => "minomo: \{reason}"
    // IBus では、候補窓に表示する
    (None, Session, Converted(candidates, index~)) =>
      candidates.at(index).description.unwrap_or("")
    _ => ""
  }
  self.update_auxiliary(
    context,
    match self.notice {
      Some(notice) if text == "" && !(after is Hidden) => "minomo: \{notice}"
      _ => text
    },
  )
}

///|
/// 補助テキストの表示を `text` にする。空文字列なら消す。
fn Server::update_auxiliary(
  self : Server,
  context : Context,
  text : String,
) -> Unit raise ServerError {
  if context.auxiliary == text {
    return
  }
  context.auxiliary = text
  self.emit(context, "UpdateAuxiliaryText", "vb", e => {
    write_text(e, text)
    e.bool(text != "")
  })
}

///|
/// 選べる候補と、選択中の候補の番号
fn candidates(state : @core.State) -> (@engine.Candidates, Int32)? {
  match @core.view(state) {
    Converted(candidates, index~) if candidates.length() > 1 =>
      Some((candidates, index))
    _ => None
  }
}

///|
/// 次の状態 `state` で候補窓の内容が変わるなら送る。`fcitx5/` は候補窓に対応していない。
fn Server::update_candidates(
  self : Server,
  context : Context,
  state : @core.State,
) -> Unit raise ServerError {
  let after = candidates(state)
  guard self.bus is IBus && candidates(context.state) != after else { return }
  let (candidates, index) = after.unwrap_or(
    (@engine.Candidates::plain("", []), 0),
  )
  self.emit(context, "UpdateLookupTable", "vb", e => {
    write_candidates(e, candidates, index)
    e.bool(after is Some(_))
  })
}

///|
fn Server::emit(
  self : Server,
  context : Context,
  name : String,
  signature : String,
  write : (@dbus.Encoder) -> Unit,
) -> Unit raise ServerError {
  let e = @dbus.Encoder::new()
  write(e)
  let destination = match self.bus {
    // ほかのプロセスに入力内容を配信しない
    Session => Some(context.client)
    // ibus-daemon は、宛先のあるシグナルを処理しない
    IBus => None
  }
  self.send(
    @dbus.build_signal(
      context.path,
      "\{self.bus.interface_prefix()}.Engine",
      name,
      e.finish(),
      signature,
      self.next_serial(),
      destination?,
    ),
  )
}
