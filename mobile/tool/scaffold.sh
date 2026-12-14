#!/usr/bin/env bash
# Creates the android/ios/web platform folders with `flutter create` when they aren't committed yet,
# and copies them into the results so they can be reviewed and committed. Run from mobile/.
set -u
R=${1:-/tmp}
if [ -d android ] && [ -d ios ]; then exit 0; fi
tmp=$(mktemp -d)
( cd "$tmp" && flutter create --org com.bugsyndicate --project-name bug_syndicate --platforms android,ios,web app ) > "$R/create.txt" 2>&1
for d in android ios web; do [ -d "$d" ] || cp -r "$tmp/app/$d" .; done
mkdir -p "$R/scaffold" && cp -r "$tmp/app/android" "$tmp/app/ios" "$tmp/app/web" "$tmp/app/.metadata" "$R/scaffold/" 2>/dev/null
echo "scaffolded" >> "$R/create.txt"
