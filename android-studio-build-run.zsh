#!/bin/zsh

set -euo pipefail
readonly BASE_DIR="${0:A:h}"
readonly USER_DOMAIN="gui/$(id -u)"

swiftc -framework AppKit "$BASE_DIR/mac-break-config.swift" "$BASE_DIR/mac-break-alert.swift" -o "$BASE_DIR/mac-break-alert"
swiftc -framework AppKit "$BASE_DIR/mac-break-config.swift" "$BASE_DIR/mac-break-status.swift" -o "$BASE_DIR/mac-break-status"
chmod +x "$BASE_DIR/mac-break-alert" "$BASE_DIR/mac-break-status"

launchctl kickstart -k "$USER_DOMAIN/com.mac.break-reminder"
launchctl kickstart -k "$USER_DOMAIN/com.mac.break-status"

print "MacBreakReminder rebuilt and relaunched."
