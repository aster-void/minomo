///|
/// アプリの代わりに打鍵を送る、IBus のクライアント。
priv struct Client {
  conn : @dbus.Connection
  mut serial : Int32
  // 打鍵中の行の結果
  mut committed : String
  mut preedit : String
  errors : Array[String]
}

///|
const BUS : String = "org.freedesktop.IBus"

///|
const INPUT_CONTEXT : String = "org.freedesktop.IBus.InputContext"

///|
/// 次の打鍵までに空ける、IBus からの通知が途絶えている時間。空けないと途中の入力のライブ変換が省かれる。
const QUIET_MS : Int32 = 100

///|
fn Client::connect(address : String) -> Client raise {
  let client = {
    conn: check(@dbus.connect_address(address)),
    serial: 2,
    committed: "",
    preedit: "",
    errors: [],
  }
  ignore(check(@dbus.hello(client.conn)))
  ignore(
    client.call("/org/freedesktop/IBus", BUS, "SetGlobalEngine", "s", e => {
      e.string("mushin")
    }),
  )
  client
}

///|
fn Client::type_line(self : Client, line : String) -> Output raise {
  self.committed = ""
  self.preedit = ""
  self.errors.clear()
  let context = self
    .call("/org/freedesktop/IBus", BUS, "CreateInputContext", "s", e => {
      e.string("mushin-dev")
    })
    .string()
  ignore(
    self.call(
      context,
      INPUT_CONTEXT,
      "SetCapabilities",
      "u",
      e => e.u32(0b1011), // IBUS_CAP_PREEDIT_TEXT | IBUS_CAP_AUXILIARY_TEXT | IBUS_CAP_FOCUS
    ),
  )
  ignore(self.call(context, INPUT_CONTEXT, "FocusIn", "", _ => ()))
  self.settle()
  for char in line {
    // mushin が処理しなかった文字は、アプリが直接入力する
    if !self.press(context, char.to_int()) {
      self.committed = "\{self.committed}\{char}"
    }
  }
  ignore(self.press(context, 0xFF0D)) // Enter
  if self.preedit != "" {
    self.errors.push("確定できない: \{self.preedit}")
  }
  let output = { text: self.committed, errors: self.errors.copy(), }
  ignore(
    self.call(context, "org.freedesktop.IBus.Service", "Destroy", "", _ => ()),
  )
  output
}

///|
fn Client::press(self : Client, context : String, keyval : Int32) -> Bool raise {
  let handled = self
    .call(context, INPUT_CONTEXT, "ProcessKeyEvent", "uuu", e => {
      e.u32(keyval)
      e.u32(0) // keycode
      e.u32(0) // modifiers
    })
    .bool()
  self.settle()
  handled
}

///|
fn Client::settle(self : Client) -> Unit raise {
  while self.conn.wait_readable(QUIET_MS) {
    ignore(self.receive())
  }
}

///|
/// 応答の body を返す。応答より先に届いた通知も処理する。
fn Client::call(
  self : Client,
  path : String,
  iface : String,
  name : String,
  signature : String,
  write : (@dbus.Encoder) -> Unit,
) -> @dbus.Decoder raise {
  let serial = self.serial
  self.serial += 1
  let e = @dbus.Encoder::new()
  write(e)
  ignore(
    check(
      @dbus.send_raw(
        self.conn,
        @dbus.build_method_call(
          BUS,
          path,
          iface,
          name,
          e.finish(),
          signature,
          serial,
        ),
      ),
    ),
  )
  for ;; {
    let (message, fields) = self.receive()
    if fields.reply_serial == Some(serial) {
      let body = @dbus.Decoder::new(message.body)
      // ERROR
      guard message.msg_type != 3 else { fail("\{name}: \{body.string()}") }
      return body
    }
  }
}

///|
fn Client::receive(self : Client) -> (@dbus.Message, @dbus.HeaderFields) raise {
  let raw = check(@dbus.recv_message(self.conn))
  guard @dbus.parse_message(raw) is Some(message) else {
    fail("D-Bus メッセージが壊れている")
  }
  let body = @dbus.Decoder::new(message.body)
  let fields = @dbus.parse_header_fields(raw)
  match fields.member {
    Some("CommitText") =>
      self.committed = "\{self.committed}\{@ibus.read_text(body)}"
    Some("UpdatePreeditText") => {
      let text = @ibus.read_text(body)
      ignore(body.u32()) // カーソル位置
      self.preedit = if body.bool() { text } else { "" }
    }
    Some("HidePreeditText") => self.preedit = ""
    Some("UpdateAuxiliaryText") => {
      let text = @ibus.read_text(body)
      if body.bool() && !self.errors.contains(text) {
        self.errors.push(text)
      }
    }
    _ => ()
  }
  (message, fields)
}

///|
fn[T] check(result : Result[T, Int32]) -> T raise {
  match result {
    Ok(value) => value
    Err(errno) => fail("D-Bus の通信に失敗した (errno \{errno})")
  }
}
