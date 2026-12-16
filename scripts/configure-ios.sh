#!/usr/bin/env bash
# Run AFTER `npx cap add ios` (macOS only: uses PlistBuddy). Safe to re-run.
# Makes the app iPad-only and lets people reach saved files from the Files app.
set -euo pipefail

PLIST="ios/App/App/Info.plist"
PBX="ios/App/App.xcodeproj/project.pbxproj"
PB=/usr/libexec/PlistBuddy

[ -f "$PLIST" ] || { echo "Run 'npx cap add ios' first ($PLIST not found)"; exit 1; }

set_key() { # key type value
  "$PB" -c "Delete :$1" "$PLIST" 2>/dev/null || true
  "$PB" -c "Add :$1 $2 $3" "$PLIST"
}

set_key CFBundleDisplayName string "Pattern Sketch"
set_key UIFileSharingEnabled bool true
set_key LSSupportsOpeningDocumentsInPlace bool true
set_key ITSAppUsesNonExemptEncryption bool false
set_key UIRequiresFullScreen bool false
set_key UIStatusBarHidden bool true
set_key UIViewControllerBasedStatusBarAppearance bool false

# iPad orientations (all four)
"$PB" -c "Delete :UISupportedInterfaceOrientations~ipad" "$PLIST" 2>/dev/null || true
"$PB" -c "Add :UISupportedInterfaceOrientations~ipad array" "$PLIST"
i=0
for o in UIInterfaceOrientationPortrait UIInterfaceOrientationPortraitUpsideDown \
         UIInterfaceOrientationLandscapeLeft UIInterfaceOrientationLandscapeRight; do
  "$PB" -c "Add :UISupportedInterfaceOrientations~ipad:$i string $o" "$PLIST"; i=$((i+1))
done

# iPad only (2 = iPad, 1 = iPhone)
sed -i.bak 's/TARGETED_DEVICE_FAMILY = "1,2";/TARGETED_DEVICE_FAMILY = 2;/g; s/TARGETED_DEVICE_FAMILY = 1;/TARGETED_DEVICE_FAMILY = 2;/g' "$PBX"
rm -f "$PBX.bak"

# Minimum iOS 15: current Xcode no longer supports a deployment target of 14.0 (Capacitor's default).
sed -i.bak 's/IPHONEOS_DEPLOYMENT_TARGET = 14\.0;/IPHONEOS_DEPLOYMENT_TARGET = 15.0;/g' "$PBX"
rm -f "$PBX.bak"
PODFILE="ios/App/Podfile"
if [ -f "$PODFILE" ]; then
  sed -i.bak "s/platform :ios, '14\.0'/platform :ios, '15.0'/" "$PODFILE"
  rm -f "$PODFILE.bak"
  # The plugin libraries (Pods) default to 14.0 too: raise them as well. Safe to re-run.
  if ! grep -q "PS_MIN_IOS" "$PODFILE"; then
    awk '{ print } /assertDeploymentTarget\(installer\)/ {
      print "  # PS_MIN_IOS: current Xcode needs iOS 15 or later for every pod"
      print "  installer.pods_project.targets.each do |t|"
      print "    t.build_configurations.each { |c| c.build_settings[\"IPHONEOS_DEPLOYMENT_TARGET\"] = \"15.0\" }"
      print "  end"
    }' "$PODFILE" > "$PODFILE.new" && mv "$PODFILE.new" "$PODFILE"
  fi
fi

# App icon: use the real Pattern Sketch artwork (icons/icon-1024.png, flat 1024x1024, no transparency)
# instead of Capacitor's default blue-X placeholder.
ICON_SRC="icons/icon-1024.png"
ICONSET="ios/App/App/Assets.xcassets/AppIcon.appiconset"
if [ -f "$ICON_SRC" ] && [ -d "ios/App/App/Assets.xcassets" ]; then
  rm -rf "$ICONSET"; mkdir -p "$ICONSET"
  cp "$ICON_SRC" "$ICONSET/AppIcon-1024.png"
  cat > "$ICONSET/Contents.json" <<'JSON'
{
  "images" : [
    { "filename" : "AppIcon-1024.png", "idiom" : "universal", "platform" : "ios", "size" : "1024x1024" }
  ],
  "info" : { "author" : "xcode", "version" : 1 }
}
JSON
  echo "App icon installed from $ICON_SRC"
else
  echo "WARNING: app icon not installed ($ICON_SRC or Assets.xcassets missing)"
fi

echo "iOS project configured for iPad."
