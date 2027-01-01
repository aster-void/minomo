#!/usr/bin/env bash
# moon.mod のバージョンの rpm と APK をビルドし、GitHub に下書きのリリースを作る。公開するとタグができる。
#   packaging/release.sh <署名鍵のディレクトリ> <リリースノートのファイル>
# 署名鍵のディレクトリには release.p12 と password を置く。podman・gh と、android/build.sh に要るものが要る。
# srpm は、MoonBit のコンパイラの再配布になるので載せない。
set -euo pipefail
keys=$(realpath "${1:?署名鍵のディレクトリを指定する}")
notes=$(realpath "${2:?リリースノートのファイルを指定する}")
cd "$(dirname "$0")/.."

git fetch origin main
if [ -n "$(git status --porcelain)" ] || [ "$(git rev-parse HEAD)" != "$(git rev-parse origin/main)" ]; then
  echo 'origin/main と同じ、変更の無い作業ツリーで実行する' >&2
  exit 1
fi
version=$(sed -n 's/^version = "\(.*\)"$/\1/p' moon.mod)
if gh release view "v$version" >/dev/null 2>&1; then
  echo "v$version のリリースは既にある" >&2
  exit 1
fi

out=$(mktemp -d)
trap 'rm -r "${out:?}"' EXIT
for fedora in 44 45; do
  packaging/build.sh "$fedora"
  mv dist/x86_64/*.rpm "$out"
done
mv "dist/minomo-$version.tar.gz" "$out"

MINOMO_KEYSTORE=$keys/release.p12 MINOMO_KEYSTORE_PASSWORD=$(<"$keys/password") android/build.sh
cp android/build/outputs/apk/release/minomo-release.apk "$out/minomo-$version-arm64.apk"

(cd "$out" && sha256sum -- * >SHA256SUMS)
gh release create "v$version" "$out"/* --draft --target "$(git rev-parse HEAD)" --title "Minomo $version" --notes-file "$notes"
