///|
/// 本物の辞書を使う。`./dev.sh --convert </dev/null` で作り、次のように実行する。
/// `MINOMO_DICTIONARY=$(echo $PWD/_build/dictionary-*) nix develop -c moon bench --release -p aster-void/minomo/engine_kurione`
test "探索" (b : @bench.T) {
  guard @env.get_env_var("MINOMO_DICTIONARY") is Some(path) else {
    fail("環境変数 MINOMO_DICTIONARY が無い")
  }
  let dictionary = @dictionary.Dictionary::parse(@unix.read_file(path))
  let symbols = "kinounokaigidehanashitanaiyouwomotonishiryouwoshuuseishitanodekakuninshitekudasai、moshimondaigaarebaashitanogozenchuumadenirenrakuwomoraerutotasukarimasu。".to_array()
  for length in [20, 40, 80, symbols.length()] {
    b.bench(name="\{length} 字", () => {
      let lattice = Lattice::new(dictionary, symbols[:length].to_owned())
      let typed = lattice.typed()
      b.keep(lattice.correct(typed, [], CORRECTED_CANDIDATES, typos=TYPOS))
    })
  }
}
