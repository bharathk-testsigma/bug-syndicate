#!/usr/bin/env bash
# CI: analyze, unit/widget tests and release builds for the Flutter app.
# Run from mobile/. Every log and status line goes to $RESULTS so the run can be read back later.
set -u
R=${RESULTS:?RESULTS not set}
mkdir -p "$R"
st() { echo "$1=$2" >> "$R/status.txt"; }

flutter --version > "$R/flutter-version.txt" 2>&1
bash tool/scaffold.sh "$R"

flutter pub get > "$R/pub-get.txt" 2>&1; st pub_get $?
cp pubspec.lock "$R/pubspec.lock" 2>/dev/null

flutter analyze --no-fatal-infos --no-fatal-warnings > "$R/analyze.txt" 2>&1; st analyze $?
flutter test --reporter expanded > "$R/test.txt" 2>&1; st test $?
# The live server the shipped APK talks to: sign in the way the app does, in a sandbox of its own.
python3 tool/prod_api_check.py > "$R/prod-api.txt" 2>&1; st prod_api $?
# Publish analyze and test results now, so they can be read before the slower release build finishes.
if [ -n "${GH_TOKEN:-}" ]; then ( bash tool/publish_results.sh "$R" ci/mobile-check > /dev/null 2>&1 ); rm -rf "$R/.git"; fi

# Maven Central sometimes answers 429 (too many requests): retry the build after a pause.
rc=1
for attempt in 1 2 3; do
  flutter build apk --release ${BUILD_ARGS:-} > "$R/build-apk.txt" 2>&1; rc=$?
  [ $rc -eq 0 ] && break
  sleep $((attempt * 45))
done
st build_apk $rc
if [ -f build/app/outputs/flutter-apk/app-release.apk ]; then
  mkdir -p "$R/apk" && cp build/app/outputs/flutter-apk/app-release.apk "$R/apk/bug-syndicate.apk"
  ls -la "$R/apk" >> "$R/build-apk.txt"
fi

grep -q '=[1-9]' "$R/status.txt" && exit 1 || exit 0
