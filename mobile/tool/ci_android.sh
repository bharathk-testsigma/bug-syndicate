#!/usr/bin/env bash
# CI: runs on the Android emulator (inside reactivecircus/android-emulator-runner). Run from mobile/.
# Builds the app against the local Bug Syndicate API (the emulator reaches the host as 10.0.2.2),
# installs it, then drives it with adb like an Appium-based tool would (tool/adb_drive.py).
set -u
R=${RESULTS:?RESULTS not set}
mkdir -p "$R/drive"
st() { echo "$1=$2" >> "$R/status.txt"; }
PKG=com.bugsyndicate.app
API=${API_FOR_EMULATOR:-http://10.0.2.2:8788/api}

adb wait-for-device
adb shell getprop ro.build.version.release > "$R/android-version.txt"
adb shell settings put global window_animation_scale 0
adb shell settings put global transition_animation_scale 0
adb shell settings put global animator_duration_scale 0
# No "isn't responding" dialogs from the launcher or system apps on a busy emulator.
adb shell settings put global hide_error_dialogs 1

# Maven Central sometimes answers 429 (too many requests): retry the build after a pause.
rc=1
for attempt in 1 2 3; do
  flutter build apk --${BUILD_MODE:-release} --dart-define=API_BASE=$API > "$R/build-emulator-apk.txt" 2>&1; rc=$?
  [ $rc -eq 0 ] && break
  sleep $((attempt * 45))
done
st build_emulator_apk $rc
APK=build/app/outputs/flutter-apk/app-${BUILD_MODE:-release}.apk
adb install -r "$APK" > "$R/install.txt" 2>&1; st install $?

adb logcat -c
timeout 2400 python3 tool/adb_drive.py "$R/drive" ${DRIVE_FLOWS:-smoke planted} > "$R/drive-console.txt" 2>&1; st drive $?
grep -c '^FAIL' "$R/drive/drive.log" > "$R/drive-failures.txt" 2>/dev/null || true
adb logcat -d -t 3000 > "$R/logcat.txt" 2>&1
grep -E "flutter|AndroidRuntime|FATAL" "$R/logcat.txt" | tail -300 > "$R/logcat-flutter.txt" || true
grep -q '=[1-9]' "$R/status.txt" && exit 1 || exit 0
