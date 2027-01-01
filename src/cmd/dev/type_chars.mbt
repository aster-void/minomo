///|
priv enum Framework {
  IBus
  Fcitx5
}

///|
/// 特殊キーの表記・keysym・修飾キー
let special_keys : Array[(String, Int32, Int32)] = [
  ("<BS>", 0xFF08, 0),
  ("<Esc>", 0xFF1B, 0),
  ("<Left>", 0xFF51, 0),
  ("<Up>", 0xFF52, 0),
  ("<Down>", 0xFF54, 0),
  ("<Tab>", 0xFF09, 0),
  ("<S-Tab>", 0xFE20, 1),
  ("<Henkan>", 0xFF23, 0),
  ("<Muhenkan>", 0xFF22, 0),
  ("<Zenkaku_Hankaku>", 0xFF2A, 0),
  ("<S-Esc>", 0xFF1B, 1),
  ("<S-Space>", 0x20, 1),
  ("<F6>", 0xFFC3, 0),
  ("<F7>", 0xFFC4, 0),
  ("<F8>", 0xFFC5, 0),
  ("<F9>", 0xFFC6, 0),
  ("<F10>", 0xFFC7, 0),
  ("<C-a>", 'a'.to_int(), 1 << 2),
  ("<C-h>", 'h'.to_int(), 1 << 2),
  ("<C-m>", 'm'.to_int(), 1 << 2),
  ("<C-[>", '['.to_int(), 1 << 2),
]

///|
/// アプリの代わりに打鍵を送る、入力メソッドフレームワークのクライアント。
priv struct Client {
  framework : Framework
  conn : @dbus.Connection
  mut serial : Int32
  // 打鍵中の行の結果
  mut committed : String
  mut preedit : String
  /// 候補の一覧。選択中の候補の前に `*` を付ける
  mut candidates : String
  errors : Array[String]
}

///|
fn Framework::bus(self : Framework) -> String {
  match self {
    IBus => "org.freedesktop.IBus"
    Fcitx5 => "org.fcitx.Fcitx5"
  }
}

///|
fn Framework::input_context(self : Framework) -> String {
  match self {
    IBus => "org.freedesktop.IBus.InputContext"
    Fcitx5 => "org.fcitx.Fcitx.InputContext1"
  }
}

///|
/// 次の打鍵までに空ける、フレームワークからの通知が途絶えている時間。空けないと途中の入力のライブ変換が省かれる。
const QUIET_MS : Int32 = 100

///|
fn Client::connect(framework : Framework, address : String) -> Client raise {
  let client = {
    framework,
    conn: check(@dbus.connect_address(address)),
    serial: 2,
    committed: "",
    preedit: "",
    candidates: "",
    errors: [],
  }
  ignore(check(@dbus.hello(client.conn)))
  if framework is IBus {
    ignore(
      client.call(
        "/org/freedesktop/IBus",
        "org.freedesktop.IBus",
        "SetGlobalEngine",
        "s",
        e => e.string("minomo"),
      ),
    )
    // 候補のクリックとページ送りは、パネルからのシグナルで届く
    ignore(
      client.call(
        "/org/freedesktop/DBus",
        "org.freedesktop.DBus",
        "RequestName",
        "su",
        e => {
          e.string("org.freedesktop.IBus.Panel")
          e.u32(0)
        },
        bus="org.freedesktop.DBus",
      ),
    )
  }
  client
}

///|
/// フォーカスのある入力コンテキストを作り、パスを返す。
fn Client::create_context(self : Client, surrounding~ : Bool) -> String raise {
  let reply = match self.framework {
    IBus =>
      self.call(
        "/org/freedesktop/IBus",
        "org.freedesktop.IBus",
        "CreateInputContext",
        "s",
        e => e.string("minomo-dev"),
      )
    Fcitx5 =>
      self.call(
        "/org/freedesktop/portal/inputmethod",
        "org.fcitx.Fcitx.InputMethod1",
        "CreateInputContext",
        "a(ss)",
        e => e.array_with(8, _ => ()),
      )
  }
  let context = reply.string()
  match self.framework {
    // IBUS_CAP_PREEDIT_TEXT | IBUS_CAP_AUXILIARY_TEXT | IBUS_CAP_LOOKUP_TABLE | IBUS_CAP_FOCUS | IBUS_CAP_SURROUNDING_TEXT
    IBus =>
      self.notify(context, "SetCapabilities", "u", e => {
        e.u32(if surrounding { 0b101111 } else { 0b1111 })
      })
    // Preedit | FormattedPreedit | SurroundingText | ClientSideInputPanel (候補の一覧とエラーを受け取る)
    Fcitx5 =>
      self.notify(context, "SetCapability", "t", e => {
        e.u32(if surrounding { 0b1010010 } else { 0b10010 })
        e.u32(1 << 7)
      })
  }
  self.notify(context, "FocusIn", "", _ => ())
  context
}

///|
fn Client::destroy_context(self : Client, context : String) -> Unit raise {
  match self.framework {
    IBus =>
      ignore(
        self.call(context, "org.freedesktop.IBus.Service", "Destroy", "", _ => {
          ()
        }),
      )
    Fcitx5 => self.notify(context, "DestroyIC", "", _ => ())
  }
}

///|
fn Client::type_line(
  self : Client,
  left : String,
  line : String,
) -> Output raise {
  self.committed = ""
  self.preedit = ""
  self.candidates = ""
  self.errors.clear()
  let context = self.create_context(surrounding=left != "")
  if left != "" {
    let (left, right) = match left.split_once("<Cursor>") {
      Some((left, right)) => (left.to_owned(), right.to_owned())
      None => (left, "")
    }
    let text = left + right
    let signature = match self.framework {
      IBus => "vuu"
      Fcitx5 => "suu"
    }
    self.notify(context, "SetSurroundingText", signature, e => {
      match self.framework {
        IBus => @minomo_dbus.write_text(e, text)
        Fcitx5 => e.string(text)
      }
      // Qt と同じく UTF-16 の長さで送る。絵文字があると、文字数を超える
      e.u32(left.length()) // カーソル
      e.u32(left.length()) // 選択範囲の端
    })
  }
  let mut rest = line[:]
  let mut burst = false
  while rest != "" {
    if rest.strip_prefix("<Burst>") is Some(next) {
      burst = true
      rest = next
      continue
    }
    if rest.strip_prefix("<FocusOut>") is Some(next) {
      self.notify(context, "FocusOut", "", _ => ())
      self.notify(context, "FocusIn", "", _ => ())
      rest = next
      continue
    }
    if rest.strip_prefix("<Candidates>") is Some(next) {
      self.committed = "\{self.committed}[\{self.candidates}]"
      rest = next
      continue
    }
    if rest.strip_prefix("<Click>") is Some(next) {
      match self.framework {
        IBus =>
          self.emit_from_panel("CandidateClicked", "uuu", e => {
            e.u32(1)
            e.u32(1) // ボタン
            e.u32(0) // 修飾キー
          })
        Fcitx5 => self.notify(context, "SelectCandidate", "i", e => e.i32(1))
      }
      rest = next
      continue
    }
    if rest.strip_prefix("<NextPage>") is Some(next) {
      match self.framework {
        IBus => self.emit_from_panel("PageDown", "", _ => ())
        Fcitx5 => self.notify(context, "NextPage", "", _ => ())
      }
      rest = next
      continue
    }
    let (name, keyval, modifiers) = special_keys
      .search_by(key => rest.has_prefix(key.0))
      .map(i => special_keys[i])
      .unwrap_or_else(() => {
        let char = rest.get_char(0).unwrap()
        let keyval = match @minomo_dbus.kana_keys.search(char) {
          Some(i) => @minomo_dbus.KANA_KEYSYM + i
          None => char.to_int()
        }
        (char.to_string(), keyval, 0)
      })
    self.press(context, name, keyval, modifiers, burst~)
    rest = rest.strip_prefix(name).unwrap()
  }
  self.press(context, "", 0xFF0D, 0) // Enter
  if self.preedit != "" {
    self.errors.push("確定できない: \{self.preedit}")
  }
  let output = { text: self.committed, errors: self.errors.copy(), }
  self.destroy_context(context)
  output
}

///|
fn Client::press(
  self : Client,
  context : String,
  name : String,
  keyval : Int32,
  modifiers : Int32,
  burst~ : Bool = false,
) -> Unit raise {
  let signature = match self.framework {
    IBus => "uuu"
    Fcitx5 => "uuubu"
  }
  let iface = self.framework.input_context()
  let write = (e : @dbus.Encoder) => {
    e.u32(keyval)
    e.u32(0) // keycode
    e.u32(modifiers)
    if self.framework is Fcitx5 {
      e.bool(false) // isRelease
      e.u32(0) // time
    }
  }
  if burst {
    ignore(self.send(context, iface, "ProcessKeyEvent", signature, write))
    return
  }
  let handled = self
    .call(context, iface, "ProcessKeyEvent", signature, write)
    .bool()
  // 処理されなかったキーは、応答の時点でアプリに届く。後から届く確定とは順序が入れ替わる
  if !handled {
    self.committed = "\{self.committed}\{name}"
  }
  self.settle()
}

///|
/// 入力コンテキストの、戻り値の無いメソッドを呼ぶ。
fn Client::notify(
  self : Client,
  context : String,
  name : String,
  signature : String,
  write : (@dbus.Encoder) -> Unit,
) -> Unit raise {
  ignore(
    self.call(context, self.framework.input_context(), name, signature, write),
  )
  self.settle()
}

///|
/// ibus-daemon に、候補ウィンドウの操作を知らせる。
fn Client::emit_from_panel(
  self : Client,
  name : String,
  signature : String,
  write : (@dbus.Encoder) -> Unit,
) -> Unit raise {
  let e = @dbus.Encoder::new()
  write(e)
  let signal = @dbus.build_signal(
    "/org/freedesktop/IBus/Panel",
    "org.freedesktop.IBus.Panel",
    name,
    e.finish(),
    signature,
    self.serial,
  )
  self.serial += 1
  ignore(check(@dbus.send_raw(self.conn, signal)))
  self.settle()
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
  bus? : String,
) -> @dbus.Decoder raise {
  let serial = self.send(path, iface, name, signature, write, bus?)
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
/// 応答を待たずにメソッドを呼び、呼び出しの番号を返す。
fn Client::send(
  self : Client,
  path : String,
  iface : String,
  name : String,
  signature : String,
  write : (@dbus.Encoder) -> Unit,
  bus~ : String = self.framework.bus(),
) -> Int32 raise {
  let serial = self.serial
  self.serial += 1
  let e = @dbus.Encoder::new()
  write(e)
  ignore(
    check(
      @dbus.send_raw(
        self.conn,
        @dbus.build_method_call(
          bus,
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
  serial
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
      self.committed = "\{self.committed}\{@minomo_dbus.read_text(body)}"
    Some("UpdatePreeditText") => {
      let text = @minomo_dbus.read_text(body)
      ignore(body.u32()) // カーソル位置
      self.preedit = if body.bool() { text } else { "" }
    }
    Some("UpdateLookupTable") => {
      let text = read_candidates(body)
      self.candidates = if body.bool() { text } else { "" }
    }
    // fcitx5
    Some("CommitString") => self.committed = "\{self.committed}\{body.string()}"
    Some("UpdateFormattedPreedit") => self.preedit = read_formatted(body)
    Some("UpdateClientSideUI") => {
      body.skip("a(si)i") // 未確定文字列、カーソル位置
      let message = read_formatted(body)
      // fcitx5 も、入力メソッドの名前を補助テキストに表示する
      if message.has_prefix("minomo: ") && !self.errors.contains(message) {
        self.errors.push(message)
      }
      body.skip("a(si)")
      self.candidates = read_client_side_candidates(body)
    }
    Some("HidePreeditText") => self.preedit = ""
    Some("UpdateAuxiliaryText") => {
      let text = @minomo_dbus.read_text(body)
      if body.bool() && !self.errors.contains(text) {
        self.errors.push(text)
      }
    }
    _ => ()
  }
  (message, fields)
}

///|
/// fcitx5 の書式付き文字列 (`a(si)`) の本文
fn read_formatted(d : @dbus.Decoder) -> String raise {
  let length = d.u32()
  d.align(8)
  let end = d.pos + length
  let mut text = ""
  while d.pos < end {
    d.align(8)
    text = "\{text}\{d.string()}"
    ignore(d.u32()) // 書式
  }
  text
}

///|
/// 候補を `|` でつなぎ、選択中の候補に `*` を付ける。
fn join_candidates(texts : Array[String], selected : Int32?) -> String {
  texts
  .mapi((i, text) => if selected == Some(i) { "*\{text}" } else { text })
  .join("|")
}

///|
/// UpdateClientSideUI の候補 (`a(ss)`) と、選択中の候補の番号 (無ければ -1)
fn read_client_side_candidates(d : @dbus.Decoder) -> String raise {
  let length = d.u32()
  d.align(8)
  let end = d.pos + length
  let texts = []
  while d.pos < end {
    d.align(8)
    ignore(d.string()) // 番号の表示
    texts.push(d.string())
  }
  join_candidates(texts, Some(d.u32()))
}

///|
/// IBusLookupTable の、表示するページの候補
fn read_candidates(d : @dbus.Decoder) -> String raise {
  let signature = d.signature()
  guard signature == "(sa{sv}uubbiavav)" else {
    fail("IBusLookupTable の署名が違う: \{signature}")
  }
  d.align(8)
  d.skip("sa{sv}")
  let size = d.u32()
  let index = d.u32()
  let is_selected = d.bool()
  d.skip("bi")
  let length = d.u32()
  let end = d.pos + length
  let texts = []
  while d.pos < end {
    texts.push(@minomo_dbus.read_text(d))
  }
  d.skip("av") // 番号
  let start = index / size * size
  join_candidates(
    texts[start:@cmp.minimum(start + size, texts.length())].to_owned(),
    if is_selected {
      Some(index - start)
    } else {
      None
    },
  )
}

///|
fn[T] check(result : Result[T, Int32]) -> T raise {
  match result {
    Ok(value) => value
    Err(errno) => fail("D-Bus の通信に失敗した (errno \{errno})")
  }
}
