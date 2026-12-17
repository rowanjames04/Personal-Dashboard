#!/bin/bash
# Builds "Personal Dashboard.app". The in-app updater runs this too, so keep it non-interactive.
#   scripts/build-app.sh [--output DIR] [--install]
set -euo pipefail
cd "$(dirname "$0")/.."

name="Personal Dashboard"
output="dist"
install=0
while [ $# -gt 0 ]; do
  case "$1" in
    --output) output="$2"; shift 2 ;;
    --install) install=1; shift ;;
    *) echo "Unknown option: $1" >&2; exit 2 ;;
  esac
done

swift build -c release --product PersonalDashboard
binary="$(swift build -c release --show-bin-path)/PersonalDashboard"

app="$output/$name.app"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$binary" "$app/Contents/MacOS/PersonalDashboard"
cp Resources/AppIcon.icns "$app/Contents/Resources/"
cp Resources/Info.plist "$app/Contents/Info.plist"

# Record exactly what was built. Uncommitted changes mean no commit describes this build.
commit=""
if git rev-parse --verify --quiet HEAD >/dev/null && [ -z "$(git status --porcelain)" ]; then
  commit="$(git rev-parse HEAD)"
fi
plist="$app/Contents/Info.plist"
/usr/libexec/PlistBuddy \
  -c "Set :CFBundleShortVersionString $(cat VERSION)" \
  -c "Set :CFBundleVersion $(git rev-list --count HEAD 2>/dev/null || echo 0)" \
  -c "Add :DashboardCommit string $commit" \
  -c "Add :DashboardRepoURL string ${DASHBOARD_REPO_URL:-https://github.com/rowanjames04/Personal-Dashboard.git}" \
  "$plist"

# An ad-hoc signature's identity is normally its hash, which changes with every build, so macOS
# would ask again for the Documents folder after each update. Naming the bundle identifier as
# the requirement keeps that permission across updates.
codesign --force --sign - -r='designated => identifier "com.rowanjames.personal-dashboard"' "$app"
echo "Built $app"

if [ "$install" = 1 ]; then
  target="/Applications/$name.app"
  # Move the finished .app in whole. Renaming a folder to .app in place makes Finder open it as a folder.
  rm -rf "$target"
  mv "$app" "$target"
  echo "Installed $target (quit and reopen it if it was running)"
fi
