#!/bin/zsh

set -euo pipefail
readonly BASE_DIR="${0:A:h}"
readonly USER_DOMAIN="gui/$(id -u)"

readonly SIGNING_PREFERENCE="$HOME/Library/Application Support/MacBreakReminder/walk-signing-identity"
signing_identity="${WALK_SIGNING_IDENTITY:-}"
if [[ -z "$signing_identity" && -r "$SIGNING_PREFERENCE" ]]; then
  signing_identity=$(<"$SIGNING_PREFERENCE")
fi
if [[ -z "$signing_identity" ]]; then
  signing_identity=$(security find-identity -v -p codesigning | awk '/"Apple Development:/ && !seen++ { print $2 }')
fi

swiftc -framework AppKit -framework Speech -framework AVFoundation \
  -Xlinker -sectcreate -Xlinker __TEXT -Xlinker __info_plist -Xlinker "$BASE_DIR/walk-alert-info.plist" \
  "$BASE_DIR/mac-break-config.swift" "$BASE_DIR/mac-break-alert.swift" -o "$BASE_DIR/mac-break-alert.new"
if [[ -n "$signing_identity" ]]; then
  codesign --force --sign "$signing_identity" --identifier com.mac.break-reminder.alert "$BASE_DIR/mac-break-alert.new"
  codesign --verify --strict "$BASE_DIR/mac-break-alert.new"
  mkdir -p "${SIGNING_PREFERENCE:h}"
  print -r -- "$signing_identity" > "$SIGNING_PREFERENCE"
fi
mv "$BASE_DIR/mac-break-alert.new" "$BASE_DIR/mac-break-alert"
swiftc -framework AppKit "$BASE_DIR/mac-break-config.swift" "$BASE_DIR/mac-break-status.swift" -o "$BASE_DIR/mac-break-status"
chmod +x "$BASE_DIR/mac-break-alert" "$BASE_DIR/mac-break-status"

launchctl kickstart -k "$USER_DOMAIN/com.mac.break-reminder"
launchctl kickstart -k "$USER_DOMAIN/com.mac.break-status"

print "MacBreakReminder rebuilt and relaunched."
