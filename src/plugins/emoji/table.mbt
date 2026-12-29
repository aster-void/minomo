///|
pub struct Entry {
  text : String
  description : String
  /// 1 つ以上あり、先頭は `description` の読み (国旗では `の旗` を除く)
  readings : Array[String]
  /// `\` に続ける綴り。1 つ以上あり、代表が先
  names : Array[String]
  /// 綴りの予測に使うキーワード
  keywords : Array[String]
}

///|
/// emoji.tsv の内容。書式は、その先頭にある。呼ぶたびに解釈する。
pub fn entries() -> Array[Entry] {
  let entries = []
  for line in emoji_tsv.split("\n") {
    if line == "" || line.has_prefix("# ") {
      continue
    }
    guard line.split("\t").map(field => field.to_owned()).to_array()
      is [text, description, readings, names, keywords] else {
      abort("emoji.tsv: \{line}")
    }
    let words = (field : String) => {
      field
      .split(" ")
      .map(word => word.to_owned())
      .filter(word => word != "")
      .to_array()
    }
    entries.push({
      text,
      description,
      readings: words(readings),
      names: words(names),
      keywords: words(keywords),
    })
  }
  entries
}
