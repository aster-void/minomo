#!/usr/bin/env bash
# 起動済みのエミュレーター (x86_64) に APK を入れ、src/androidTest を実行する。
# AGP の connectedReleaseAndroidTest は、環境変数 ANDROID_ADB_SERVER_PORT を無視し、テストを 1 件も実行できなくても成功する
set -euo pipefail
cd "$(dirname "$0")"
./build.sh -Pabi=x86_64 assembleRelease assembleReleaseAndroidTest
adb=$ANDROID_HOME/platform-tools/adb
"$adb" install -r build/outputs/apk/release/minomo-release.apk
"$adb" install -r build/outputs/apk/androidTest/release/minomo-release-androidTest.apk
"$adb" logcat -c
# am instrument は、テストが失敗しても 0 で終わる
"$adb" shell am instrument -w io.github.aster_void.minomo.test/androidx.test.runner.AndroidJUnitRunner | tee /dev/stderr | grep -q '^OK ('
"$adb" logcat -d -s KeyboardTest
