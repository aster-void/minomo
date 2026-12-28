///|
/// Mozc の辞書と data/ の一覧から、mushin が実行時に読む辞書を作る。
fn main {
  try {
    guard @env.args() is [_, mozc, data, out] else {
      fail(
        "usage: build_dictionary <Mozc の data/dictionary_oss> <data> <出力>",
      )
    }
    let text = path => @utf8.decode(@dictionary.read_file(path))
    let words = []
    for i in 0..<10 {
      words.push(text("\{mozc}/dictionary0\{i}.txt"))
    }
    let plugins = @enabled.plugins()
    @dictionary.write_file(
      out,
      @dictionary.build(
        {
          words,
          connections: text("\{mozc}/connection_single_column.txt"),
          parts: text("\{mozc}/id.def"),
          english: ["words", "names", "acronyms"].map(name => {
            text("\{data}/english/\{name}.txt")
          }),
          excluded: text("\{data}/excluded-readings.tsv"),
        },
        symbols => @plugins.preprocess(plugins, symbols),
      ),
    )
  } catch {
    error => abort("build_dictionary: \{Repr(error)}")
  }
}
