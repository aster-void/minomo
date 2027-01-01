///|
/// 空行と注釈 (`#` だけの行か、`# ` で始まる行) を除いた行
pub fn lines(text : String) -> Array[String] {
  text
  .split("\n")
  .filter(line => !(line == "" || line == "#" || line.has_prefix("# ")))
  .map(line => line.to_owned())
  .to_array()
}

///|
/// `lines` の行を、タブで区切った欄に分けたもの
pub fn rows(text : String) -> Array[Array[String]] {
  lines(text).map(line => {
    line.split("\t").map(field => field.to_owned()).to_array()
  })
}
