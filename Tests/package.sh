set -eu
app=build/Muse.app
ext="$app/Contents/PlugIns/MuseEffect.appex"
test -x "$app/Contents/MacOS/Muse"
test -x "$ext/Contents/MacOS/MuseEffect"
plutil -lint "$app/Contents/Info.plist" "$ext/Contents/Info.plist"
codesign --verify --deep --strict "$app"
echo "Signed app and extension passed"
