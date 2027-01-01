#!/usr/bin/env bash
# APK をビルドする。mise と、環境変数 ANDROID_HOME (Android SDK) が要る。
#   android/build.sh [Gradle の引数...]   # 省略すると assembleRelease
# x86_64 のエミュレーターで使う APK は -Pabi=x86_64 を付ける
set -euo pipefail
cd "$(dirname "$0")/.."
if [ -z "${MINOMO_LLAMA:-}" ]; then
  exec nix develop -c android/build.sh "$@"
fi
: "${ANDROID_HOME:?Android SDK のパスを指定する}"
export PATH=$PATH:$HOME/.moon/bin MISE_TRUSTED_CONFIG_PATHS=$PWD/android
out=$PWD/android/build/minomo
mkdir -p "$out/assets"

moon run --release --target native src/cmd/build_dictionary -- "$MINOMO_SOURCES" dictionary "$out/dictionary.new"
# 更新時刻が変わると、90 MB の埋め込みをやり直す
if cmp -s "$out/dictionary.new" "$out/dictionary"; then
  rm "$out/dictionary.new"
else
  mv "$out/dictionary.new" "$out/dictionary"
fi

license() {
  printf '\n\n======== %s ========\n\n' "$1"
  cat
}
{
  # rpm の %license のうち、GPU のもの (shaderc など) を除いたもの
  echo 'Minomo (GPL-3.0-or-later) と、同梱物のライセンス'
  license Minomo <LICENSE
  license 'llama.cpp' <"$MINOMO_LLAMA/LICENSE"
  license 'zenz-v3.2-small (Miwa Keita)' <<<'https://huggingface.co/Miwa-Keita/zenz-v3.2-small-gguf
CC BY-SA 4.0: https://creativecommons.org/licenses/by-sa/4.0/'
  license Mozc <"$MINOMO_SOURCES/LICENSE.mozc"
  license 'Mozc の辞書' <"$MINOMO_SOURCES/LICENSE.mozc-dictionary"
  license Meltype <"$MINOMO_SOURCES/LICENSE.meltype-notices"
  license 'Meltype の辞書' <"$MINOMO_SOURCES/LICENSE.meltype-dictionary"
  license SCOWL <"$MINOMO_SOURCES/LICENSE.scowl"
  for file in packaging/LICENSE.*; do
    license "${file##*.}" <"$file"
  done
  license 'toml-parser・Kotlin の標準ライブラリ・MoonBit のランタイムと標準ライブラリ・LLVM の libc++ (LLVM exception 付き)' <third_party/toml/LICENSE
} >"$out/assets/licenses.txt"

if [ $# -eq 0 ]; then
  set -- assembleRelease
fi
cd android
mise install java gradle
mise exec java gradle -- gradle --no-daemon "$@"
find build/outputs -name '*.apk' -exec ls -l {} +
