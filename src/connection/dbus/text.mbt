///|
/// IBusText のシリアライズ形式。`underline` は IBUS_ATTR_UNDERLINE_*。
pub fn write_text(
  e : @moondbus.Encoder,
  text : String,
  underline? : Int32,
) -> Unit {
  e.variant_with("(sa{sv}sv)", e => {
    e.struct_with(e => {
      e.string("IBusText")
      e.array_with(8, _ => ())
      e.string(text)
      e.variant_with("(sa{sv}av)", e => {
        e.struct_with(e => {
          e.string("IBusAttrList")
          e.array_with(8, _ => ())
          e.array_with(1, e => {
            if underline is Some(underline) {
              e.variant_with("(sa{sv}uuuu)", e => {
                e.struct_with(e => {
                  e.string("IBusAttribute")
                  e.array_with(8, _ => ())
                  e.u32(1) // IBUS_ATTR_TYPE_UNDERLINE
                  e.u32(underline)
                  e.u32(0)
                  e.u32(text.char_length())
                })
              })
            }
          })
        })
      })
    })
  })
}

///|
/// 候補の一覧の 1 ページの候補の数。GNOME Shell は、1 ページの 17 個目以降を表示しない
const PAGE_SIZE : Int32 = 9

///|
/// IBusLookupTable のシリアライズ形式。候補に説明を付ける。クライアントは、`index` の候補のあるページを表示する。
fn write_candidates(
  e : @moondbus.Encoder,
  candidates : @engine.Candidates,
  index : Int32?,
) -> Unit {
  e.variant_with("(sa{sv}uubbiavav)", e => {
    e.struct_with(e => {
      e.string("IBusLookupTable")
      e.array_with(8, _ => ())
      e.u32(PAGE_SIZE)
      e.u32(index.unwrap_or(0))
      e.bool(index is Some(_)) // 選択中の候補を強調するか
      e.bool(true) // 最後の候補の次は先頭
      e.i32(1) // IBUS_ORIENTATION_VERTICAL
      e.array_with(1, e => {
        for i in 0..<candidates.length() {
          let { text, description, } = candidates.at(i)
          write_text(
            e,
            match description {
              Some(description) => "\{text} (\{description})"
              None => text
            },
          )
        }
      })
      // 空にすると番号が表示されるが、数字キーでは候補を選べない
      e.array_with(1, e => {
        for _ in 0..<candidates.length() {
          write_text(e, " ")
        }
      })
    })
  })
}

///|
pub fn read_text(d : @moondbus.Decoder) -> String raise @moondbus.DecodeError {
  let signature = d.signature()
  guard signature == "(sa{sv}sv)" else {
    raise DecodeError("IBusText の署名が違う: \{signature}")
  }
  d.align(8)
  d.skip("sa{sv}")
  let text = d.string()
  d.skip("v")
  text
}

///|
/// SetSurroundingText の body から、カーソル (選択範囲があればその範囲) の左と右の文字列を読む。
/// カーソルを UTF-16 の長さで送るアプリ (Qt) では、絵文字があると範囲を超える。どこまでが左かわからないので、どちらも空文字列にする。
fn read_surrounding(
  d : @moondbus.Decoder,
) -> (String, String) raise @moondbus.DecodeError {
  let chars = read_text(d).to_array()
  let cursor = d.u32()
  let anchor = d.u32()
  let start = @cmp.minimum(cursor, anchor)
  let end = @cmp.maximum(cursor, anchor)
  guard start >= 0 && end <= chars.length() else { return ("", "") }
  (String::from_array(chars[:start]), String::from_array(chars[end:]))
}
