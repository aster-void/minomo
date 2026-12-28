///|
#borrow(path)
extern "C" fn read_file_ffi(path : Bytes) -> Bytes = "mushin_read_file"

///|
#borrow(path, bytes)
extern "C" fn write_file_ffi(path : Bytes, bytes : Bytes, size : Int32) -> Bool = "mushin_write_file"

///|
pub fn read_file(path : String) -> Bytes raise {
  let bytes = read_file_ffi(@utf8.encode("\{path}\u{0}"))
  guard bytes.length() > 0 else { fail("読み込めない: \{path}") }
  bytes
}

///|
pub fn write_file(path : String, bytes : Bytes) -> Unit raise {
  guard write_file_ffi(@utf8.encode("\{path}\u{0}"), bytes, bytes.length()) else {
    fail("書き込めない: \{path}")
  }
}
