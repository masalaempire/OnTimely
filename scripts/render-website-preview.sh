#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
output="Design/WebsitePreview-$(date +%Y%m%d-%H%M%S)"
scratch=$(mktemp -d /private/tmp/OnTimelyPreview.XXXXXXXX)
trap 'rm -rf -- "$scratch"' EXIT
app="$scratch/WebsitePreview.app/Contents"
mkdir -p "$app/MacOS" "$scratch/tmp"
cat > "$app/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>local.ontimely.WebsitePreview</string>
<key>CFBundleExecutable</key><string>WebsitePreview</string>
<key>CFBundleName</key><string>WebsitePreview</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>LSUIElement</key><true/>
</dict></plist>
PLIST

# Only the shared views, models and local stores. No app entry point, AppPersistence,
# updater, notifications, calendar service, global shortcut or exchange-rate client.
sources=(OnTimely/Core/{Models,Services,Utilities}/*.swift OnTimely/{Models,Utilities}/*.swift
         OnTimely/Services/{AppRuntime,NoteStore,SubscriptionStore}.swift scripts/WebsitePreview/*.swift)
for view in OnTimely/Views/*.swift; do
    case "$view" in
        */AboutView.swift|*/SettingsView.swift|*/SetupHelperView.swift|*/CalendarImportView.swift|*/QuickAddPanel.swift) continue ;;
    esac
    sources+=("$view")
done
xcrun swiftc -swift-version 6 -D WEBSITE_PREVIEW -parse-as-library -j 6 \
    -module-cache-path "$PWD/.build/website-preview/modules" \
    "${sources[@]}" -o "$app/MacOS/WebsitePreview"

# Deny even accidental access to the normal app's storage. Fail if the sandbox cannot start.
library="$HOME/Library"
# Keep the example day at lunchtime, regardless of when the tool runs. Etc/GMT uses reversed signs.
zone=$(printf 'Etc/GMT%+d' "$((10#$(date -u +%H) - 13))")
TZ="$zone" HOME="$scratch" CFFIXED_USER_HOME="$scratch" TMPDIR="$scratch/tmp/" \
    /usr/bin/sandbox-exec -D "LIBRARY=$library" -f scripts/WebsitePreview/preview.sb \
    "$app/MacOS/WebsitePreview" -AppleShowScrollBars WhenScrolling -AppleLocale en_US -AppleLanguages '(en)' -payments.forecastCurrency USD
mkdir "$output"
cp -R "$scratch/images/" "$output/"
echo "Saved $PWD/$output"
