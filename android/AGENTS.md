## エージェントメモ欄

- 変換は `src/cmd/android` (MoonBit) を `moon build` で静的ライブラリにし、CMake が `jni.c`・llama.cpp・辞書・モデルとまとめて `libminomo.so` にする。`Engine.kt` と `src/connection/jni` は JSON でやりとりし、形式は `src/connection/jni` のテストにある
- 辞書とモデルは `#embed` で `libminomo.so` に埋め込む。`.so` は APK の中に無圧縮・16 KB 境界で置かれるので、展開せずに mmap でき、辞書は匿名メモリを使わない
- 未確定の打鍵を破棄するときは、`Reset` を送らずに `Engine.reset` で入力欄の ID を変える。推論中に破棄しても、遅れて届いた指示を、移動した後のカーソルの位置に適用しないため
- 打鍵・変換結果・クリップボードの内容を logcat に出さない。例外の理由にも含めない
- llama.cpp とモデルのバージョンは `flake.nix` の devShell で決まる
- 動作は、エミュレーター (API 36、x86_64) を起動してから `android/test.sh` で確認する (約 3 分)。1 打鍵ごとの、打鍵とライブ変換を表示するまでの時間も出力する
- 見た目の変更は、ライトテーマ・ダークテーマ・横画面のスクリーンショットで確認する。`adb shell input text` はキーボードを経由しないので、`input tap` でキーを押す
- エミュレーターの CPU には AVX2 が無く、応答時間は実機と比べられない。arm64 だけが、積和命令 (i8mm) 用に重みを並べ替えた複製を匿名メモリに作る
