///|
/// 本物の辞書を使う。`./dev.sh --convert </dev/null` で作り、次のように実行する。
/// `MINOMO_DICTIONARY=$(echo $PWD/_build/dictionary-*) nix develop -c moon bench --release -p aster-void/minomo/engine_kurione`
test "探索" (b : @bench.T) {
  guard @env.get_env_var("MINOMO_DICTIONARY") is Some(path) else {
    fail("環境変数 MINOMO_DICTIONARY が無い")
  }
  let dictionary = @dictionary.Dictionary::parse(@unix.read_file(path))
  let symbols = "kinounokaigidehanashitanaiyouwomotonishiryouwoshuuseishitanodekakuninshitekudasai、moshimondaigaarebaashitanogozenchuumadenirenrakuwomoraerutotasukarimasu。sorekara、raishuunoyoteinitsuitemosoudansasetekudasai".to_array()
  b.bench(name="1 文字ずつ打鍵", () => {
    let search = Search::new(dictionary)
    for end in 1..<=symbols.length() {
      b.keep(search.run(symbols[:end].to_owned(), CANDIDATES))
    }
  })
  b.bench(name="一括", () => {
    b.keep(Search::new(dictionary).run(symbols, CANDIDATES))
  })
}
