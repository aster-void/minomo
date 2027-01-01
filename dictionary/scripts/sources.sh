#!/usr/bin/env bash
# build_dictionary に渡す材料と、そのライセンス (LICENSE.*) を、決まった名前で <出力> に並べる。flake.nix と rpm の両方から使う。
#   dictionary/scripts/sources.sh <ダウンロードしたファイルのディレクトリ> <出力>
# ダウンロードするファイルの名前は、flake.nix と packaging/minomo.spec で揃える。
set -euo pipefail
export LC_ALL=C
downloads=$(realpath "$1")
mkdir "$2"
out=$(realpath "$2")
scripts=$(realpath "$(dirname "$0")")
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

# unpack <アーカイブ> <中のパス>...: 先頭のディレクトリを除いて、カレントディレクトリに展開する
unpack() {
  tar -xzf "$downloads/$1" --strip-components=1 --wildcards --no-wildcards-match-slash "${@:2}"
}

mkdir "$tmp/mozc" "$tmp/meltype"
cd "$tmp/mozc"
unpack mozc.tar.gz '*/LICENSE' '*/src/data/dictionary_oss'
mkdir "$out/mozc"
cp src/data/dictionary_oss/{id.def,connection_single_column.txt,dictionary0[0-9].txt} "$out/mozc/"
cp LICENSE "$out/LICENSE.mozc"
cp src/data/dictionary_oss/README.txt "$out/LICENSE.mozc-dictionary"

cd "$tmp/meltype"
unpack meltype.tar.gz '*/THIRD-PARTY-NOTICES.md' '*/dictionaries/words'
cp THIRD-PARTY-NOTICES.md "$out/LICENSE.meltype-notices"
cd dictionaries/words
# 最後の行に改行の無いファイルを、次のファイルとつなげない
awk 1 *.txt > "$out/meltype.txt"
# 出典とライセンスは、辞書のファイルごとに先頭のコメントにある
awk 'FNR == 1 { header = 1; print "== " FILENAME } !/^#/ { header = 0 } header' *.txt > "$out/LICENSE.meltype-dictionary"

bash "$scripts/scowl.sh" "$downloads/scowl.tar.gz" > "$out/scowl.txt"
tar -xzOf "$downloads/scowl.tar.gz" --wildcards '*/Copyright' > "$out/LICENSE.scowl"

bash "$scripts/mozc-ut.sh" "$downloads"/mozcdic-ut-{edict2,place-names,sudachidict,neologd}.txt.bz2 > "$out/mozc-ut.txt"
bash "$scripts/names.sh" "$downloads/simple-icons.json" "$downloads/nixpkgs.tar.gz" > "$out/names.txt"
cp "$downloads/e2k.jsonl" "$out/"
