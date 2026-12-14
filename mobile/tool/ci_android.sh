#!/usr/bin/env bash
# CI: runs on the Android emulator (inside reactivecircus/android-emulator-runner). Run from mobile/.
set -u
R=${RESULTS:?RESULTS not set}
mkdir -p "$R"
st() { echo "$1=$2" >> "$R/status.txt"; }
PKG=com.bugsyndicate.bug_syndicate

adb wait-for-device
adb shell getprop ro.build.version.release > "$R/android-version.txt"
flutter build apk --debug > "$R/build-debug.txt" 2>&1; st build_debug $?
adb install -r build/app/outputs/flutter-apk/app-debug.apk > "$R/install.txt" 2>&1; st install $?
adb shell monkey -p $PKG -c android.intent.category.LAUNCHER 1 > /dev/null 2>&1
sleep 20
for i in 1 2 3; do
  adb shell uiautomator dump /sdcard/ui.xml > /dev/null 2>&1
  adb pull /sdcard/ui.xml "$R/ui-$i.xml" > /dev/null 2>&1
  sleep 3
done
adb exec-out screencap -p > "$R/screen.png"
adb logcat -d -t 400 > "$R/logcat.txt" 2>&1
grep -q '=[1-9]' "$R/status.txt" && exit 1 || exit 0
