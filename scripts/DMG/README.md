# Packaging OnTimely

Use a macOS Release build for Apple silicon, Python with `dmgbuild==2.0.0`,
and the Sparkle tools matching the version in `Package.resolved`. The existing
Sparkle Keychain account uses the app's bundle identifier.

Run from the repository root after incrementing both version numbers. Set
`app` to the Release product and `sparkle` to the distribution's bin directory.
Use a fresh output directory for each release to avoid overwriting a signed DMG.

```bash
set -eu
app="$PWD/.build/Release/Build/Products/Release/OnTimely.app"
sparkle="$PWD/.build/sparkle-distribution/bin"
info="$app/Contents/Info.plist"
version=$(plutil -extract CFBundleShortVersionString raw "$info")
build=$(plutil -extract CFBundleVersion raw "$info")
account=$(plutil -extract CFBundleIdentifier raw "$info")
out="$PWD/dist/$version"
art="$PWD/.build/dmg-art/$version"
mkdir -p dist
mkdir "$out"

codesign --verify --deep --strict --all-architectures "$app"
swift scripts/DMG/Background.swift "$art"
python3 -m dmgbuild -s scripts/DMG/settings.py \
    -D app="$app" -D background="$art/background.png" OnTimely "$out/OnTimely.dmg"
hdiutil verify "$out/OnTimely.dmg"

cp appcast.xml "$out/appcast.xml"
"$sparkle/generate_appcast" --account "$account" --versions "$build" \
    --maximum-versions 0 --maximum-deltas 0 \
    --download-url-prefix "https://github.com/masalaempire/OnTimely/releases/download/v$version/" "$out"
signature=$(xmllint --xpath 'string(/rss/channel/item[1]/enclosure/@*[local-name()="edSignature"])' "$out/appcast.xml")
test "$("$sparkle/generate_keys" --account "$account" -p)" = "$(plutil -extract SUPublicEDKey raw "$info")"
"$sparkle/sign_update" --account "$account" --verify "$out/OnTimely.dmg" "$signature"
diff -u appcast.xml "$out/appcast.xml" || test "$?" = 1
```

Review the version, URL and byte count in the diff. Copy the verified feed to the repository
root with `cp "$out/appcast.xml" appcast.xml`. Attach the unchanged
`OnTimely.dmg` to the matching `v<version>` release. Sparkle signs the exact
bytes of the disk image, so any repackaging requires a new signature.
