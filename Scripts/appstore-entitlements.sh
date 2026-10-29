#!/bin/sh
# Writes the entitlements for the App Store signature: the sandbox keys from
# Resources/Scrapbench.entitlements plus the application and team identifiers
# from the provisioning profile. Xcode adds those two itself; a hand-made
# codesign does not, and without them App Store Connect rejects the bundle
# and the data protection keychain answers errSecMissingEntitlement.
# Usage: Scripts/appstore-entitlements.sh <profile.provisionprofile|decoded.plist> <out.entitlements>
set -eu
profile="$1"; out="$2"
work="$(mktemp -d)"
if plutil -lint "$profile" >/dev/null 2>&1; then
    cp "$profile" "$work/profile.plist"
else
    security cms -D -i "$profile" > "$work/profile.plist"
fi
app_id="$(/usr/libexec/PlistBuddy -c 'Print :Entitlements:com.apple.application-identifier' "$work/profile.plist")"
team_id="$(/usr/libexec/PlistBuddy -c 'Print :Entitlements:com.apple.developer.team-identifier' "$work/profile.plist")"
cp Resources/Scrapbench.entitlements "$out"
/usr/libexec/PlistBuddy -c "Add :com.apple.application-identifier string $app_id" \
                        -c "Add :com.apple.developer.team-identifier string $team_id" "$out"
rm -rf "$work"
echo "entitlements for $app_id written to $out"
