#!/bin/zsh
# The archive to upload (docs/ios/README.md, "Yours to do, in order", 12 and 15):
#
#     ios/Tools/archive-release.sh
#
# From the commit that is checked out, with the team and the addresses of
# ios/Config/Local.xcconfig. It looks under ios/ for what that commit doesn't
# have (iCloud Drive's copies stop the build), archives a Release build signed
# with the team, puts the archive where Xcode's Organizer lists it, and reads
# it with check-release.mjs. The first time, Xcode registers the app's ids with
# the team: app.ethogram with HealthKit, app.ethogram.widgets, and the App
# Group group.app.ethogram. It uploads nothing: that is the Organizer's.
#
# A Mac's. Xcode must hold the team's Apple Account (Xcode › Settings ›
# Accounts); without one it stops and says so.
set -eu
cd "$(dirname "$0")/../.."

if [[ ! -f ios/Config/Local.xcconfig ]]; then
  echo "ios/Config/Local.xcconfig is missing: copy Local.xcconfig.example there and fill it in."
  exit 1
fi

strays=$(git status --porcelain --untracked-files=all -- ios)
if [[ -n "$strays" ]]; then
  echo "Under ios/, git sees what the commit doesn't have:"
  echo "$strays"
  echo
  echo "Xcode compiles every file there. Commit or put back what is yours. iCloud Drive's"
  echo "copies (\"… 2.swift\") are listed by: git clean -n -- ios, and deleted by: git clean -f -- ios"
  exit 1
fi

version=$(sed -n 's/^ *MARKETING_VERSION: *"\(.*\)".*/\1/p' ios/project.yml | head -1)
build=$(sed -n 's/^ *CURRENT_PROJECT_VERSION: *"\(.*\)".*/\1/p' ios/project.yml | head -1)
commit=$(git rev-parse --short HEAD)
archive="$HOME/Library/Developer/Xcode/Archives/$(date +%Y-%m-%d)/Ethogram $version ($build) $commit.xcarchive"
if [[ -e "$archive" ]]; then
  echo "It is there already: $archive"
  exit 1
fi

log=$(mktemp -t ethogram-archive)
echo "Archiving Ethogram $version ($build) from $commit. This takes a few minutes."
if ! xcodebuild -project ios/Tracker.xcodeproj -scheme Tracker -configuration Release \
    -destination 'generic/platform=iOS' -archivePath "$archive" -skipMacroValidation \
    -allowProvisioningUpdates TRACKER_COMMIT="$commit" TRACKER_BUILD_TIMESTAMP="$(date +%s)" \
    archive > "$log" 2>&1; then
  grep -E "error:|ARCHIVE FAILED" "$log" | sort -u | cut -c1-400
  if grep -q "No Accounts" "$log"; then
    echo
    echo "Xcode has no Apple Account: add the team's in Xcode › Settings › Accounts, then run this again."
  fi
  echo "The whole log: $log"
  exit 1
fi

# Exits 1 with a line for each fault; an unsigned build is said, not a fault.
if ! report=$(node ios/Tools/check-release.mjs "$archive"); then
  echo "$report"
  echo
  echo "check-release.mjs found faults: don't upload this one."
  exit 1
fi
echo "$report"
if [[ "$report" == *"NOT SIGNED"* ]]; then
  echo
  echo "It isn't signed: don't upload this one."
  exit 1
fi

echo
echo "$archive"
echo "In Xcode: Window › Organizer › Archives, choose it, then Distribute App › App Store Connect."
