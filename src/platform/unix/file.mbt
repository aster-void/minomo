///|
#borrow(path, ok)
extern "C" fn read_file_ffi(path : Bytes, ok : FixedArray[Int32]) -> Bytes = "minomo_read_file"

///|
#borrow(path, bytes)
extern "C" fn write_file_ffi(path : Bytes, bytes : Bytes, size : Int32) -> Bool = "minomo_write_file"

///|
#borrow(path, bytes)
extern "C" fn append_file_ffi(
  path : Bytes,
  bytes : Bytes,
  size : Int32,
) -> Bool = "minomo_append_file"

///|
#borrow(path)
extern "C" fn exists_ffi(path : Bytes) -> Bool = "minomo_exists"

///|
fn c_string(text : String) -> Bytes {
  @utf8.encode("\{text}\u{0}")
}

///|
pub fn read_file(path : String) -> Bytes raise {
  let ok = FixedArray::make(1, 0)
  let bytes = read_file_ffi(c_string(path), ok)
  guard ok[0] == 1 else { fail("読み込めない: \{path}") }
  bytes
}

///|
pub fn write_file(path : String, bytes : Bytes) -> Unit raise {
  guard write_file_ffi(c_string(path), bytes, bytes.length()) else {
    fail("書き込めない: \{path}")
  }
}

///|
/// 無ければ、本人だけが読めるファイルを作る。成功したかを返す
pub fn append_file(path : String, text : String) -> Bool {
  let bytes = @utf8.encode(text)
  append_file_ffi(c_string(path), bytes, bytes.length())
}

///|
/// ファイルが無ければ None
pub fn read_file_if_exists(path : String) -> Bytes? raise {
  if exists_ffi(c_string(path)) {
    Some(read_file(path))
  } else {
    None
  }
}
