#!/bin/zsh
set -euo pipefail

if (( $# > 1 )) || { (( $# == 1 )) && [[ "$1" != --check ]]; }; then
  print -u2 "Usage: ./install.zsh [--check]"
  exit 2
fi

readonly SOURCE_DIR="${0:A:h}"
readonly INSTALL_DIR="$HOME/Library/Application Support/MacBreakReminder"
readonly AGENT_DIR="$HOME/Library/LaunchAgents"
readonly DESKTOP_LAUNCHER="$HOME/Desktop/Mac Break.app"
readonly LAUNCHER_ID="com.mac.break-reminder.launcher"
readonly USER_DOMAIN="gui/$(id -u)"
readonly SIGNING_PREFERENCE="$INSTALL_DIR/walk-signing-identity"
# A release archive (see build-release.zsh) ships ready-made binaries: no developer tools needed.
readonly PREBUILT_DIR="$SOURCE_DIR/prebuilt"
integer prebuilt=0
[[ -x "$PREBUILT_DIR/mac-break-alert" && -x "$PREBUILT_DIR/mac-break-status" ]] && prebuilt=1

if [[ "$(uname -s)" != Darwin ]] || (( EUID == 0 )); then
  print -u2 "Run this as your normal macOS user, without sudo."
  exit 1
fi
if (( prebuilt == 0 )) && ! xcode-select -p >/dev/null 2>&1; then
  print -u2 "Install the Apple Command Line Tools with xcode-select --install, then try again."
  exit 1
fi
if [[ ${1:-} != --check ]] && ! launchctl print "$USER_DOMAIN" >/dev/null 2>&1; then
  print -u2 "Sign in to the macOS desktop before installing Mac Break."
  exit 1
fi

stage=$(mktemp -d "${TMPDIR:-/tmp}/walk-install.XXXXXXXX")
trap 'rm -rf -- "$stage"' EXIT

signing_identity="${WALK_SIGNING_IDENTITY:-}"
if [[ -z "$signing_identity" && -r "$SIGNING_PREFERENCE" ]]; then
  signing_identity=$(<"$SIGNING_PREFERENCE")
fi
if [[ -z "$signing_identity" ]]; then
  signing_identity=$(security find-identity -v -p codesigning | awk '/"Apple Development:/ && !seen++ { print $2 }')
fi

if (( prebuilt == 1 )); then
  cp "$PREBUILT_DIR/mac-break-alert" "$PREBUILT_DIR/mac-break-status" "$stage/"
else
  swiftc -framework AppKit -framework Speech -framework AVFoundation \
    -Xlinker -sectcreate -Xlinker __TEXT -Xlinker __info_plist -Xlinker "$SOURCE_DIR/walk-alert-info.plist" \
    "$SOURCE_DIR/mac-break-config.swift" "$SOURCE_DIR/mac-break-alert.swift" -o "$stage/mac-break-alert"
  swiftc -framework AppKit "$SOURCE_DIR/mac-break-config.swift" "$SOURCE_DIR/mac-break-status.swift" -o "$stage/mac-break-status"
fi
if [[ -n "$signing_identity" ]]; then
  codesign --force --sign "$signing_identity" --identifier com.mac.break-reminder.alert "$stage/mac-break-alert"
  codesign --verify --strict "$stage/mac-break-alert"
elif (( prebuilt == 0 )); then
  print "No development signing identity found. macOS may request dictation permissions again after updates."
fi
zsh -n "$SOURCE_DIR/timing.conf"

make_agent() {
  local label=$1 script=$2 plist="$stage/$1.plist"
  plutil -create xml1 "$plist"
  plutil -insert Label -string "$label" "$plist"
  plutil -insert ProgramArguments -array "$plist"
  plutil -insert ProgramArguments.0 -string /bin/zsh "$plist"
  plutil -insert ProgramArguments.1 -string "$INSTALL_DIR/$script" "$plist"
  plutil -insert WorkingDirectory -string "$INSTALL_DIR" "$plist"
  plutil -insert LimitLoadToSessionType -string Aqua "$plist"
  plutil -insert RunAtLoad -bool YES "$plist"
  plutil -insert KeepAlive -bool YES "$plist"
  plutil -insert StandardOutPath -string "$INSTALL_DIR/$label.log" "$plist"
  plutil -insert StandardErrorPath -string "$INSTALL_DIR/$label.error.log" "$plist"
  plutil -lint "$plist"
}

agents=(com.mac.break-reminder com.mac.break-status)
make_agent "$agents[1]" mac-break-reminder.zsh
make_agent "$agents[2]" mac-break-status-runner.zsh

launcher="$stage/Mac Break.app"
/usr/bin/osacompile -o "$launcher" <<'APPLESCRIPT'
on run
  set userDomain to "gui/" & (do shell script "/usr/bin/id -u")
  set agentFolder to (POSIX path of (path to home folder)) & "Library/LaunchAgents/"
  repeat with jobLabel in {"com.mac.break-reminder", "com.mac.break-status"}
    set serviceTarget to quoted form of (userDomain & "/" & jobLabel)
    set agentPlist to quoted form of (agentFolder & jobLabel & ".plist")
    try
      do shell script "/bin/launchctl print " & serviceTarget & " >/dev/null 2>&1 || /bin/launchctl bootstrap " & quoted form of userDomain & " " & agentPlist & " || /bin/launchctl print " & serviceTarget & " >/dev/null"
    on error errorMessage
      display alert "Mac Break couldn’t start." message errorMessage
      return
    end try
  end repeat
end run
APPLESCRIPT
launcher_plist="$launcher/Contents/Info.plist"
plutil -replace CFBundleIdentifier -string "$LAUNCHER_ID" "$launcher_plist"
plutil -replace LSUIElement -bool YES "$launcher_plist"
codesign --force --sign - "$launcher"
codesign --verify --strict "$launcher"

if [[ ${1:-} == --check ]]; then
  print "Build, LaunchAgent and desktop launcher checks passed. Mac Break was not installed."
  exit 0
fi

if [[ -e "$DESKTOP_LAUNCHER" || -L "$DESKTOP_LAUNCHER" ]]; then
  existing_id=$(plutil -extract CFBundleIdentifier raw "$DESKTOP_LAUNCHER/Contents/Info.plist" 2>/dev/null) || existing_id=""
  if [[ -L "$DESKTOP_LAUNCHER" || "$existing_id" != "$LAUNCHER_ID" ]]; then
    print -u2 "A different item named Mac Break.app already exists on the Desktop."
    exit 1
  fi
fi
ditto "$launcher" "$DESKTOP_LAUNCHER"

mkdir -p "$INSTALL_DIR" "$AGENT_DIR"
if [[ ! -e "$INSTALL_DIR/timing.conf" && ! -L "$INSTALL_DIR/timing.conf" ]]; then
  cp -n "$SOURCE_DIR/timing.conf" "$INSTALL_DIR/timing.conf"
fi

install -m 644 "$SOURCE_DIR/timing.conf" "$INSTALL_DIR/.timing.defaults.conf.install"
mv -f "$INSTALL_DIR/.timing.defaults.conf.install" "$INSTALL_DIR/timing.defaults.conf"

# Replace executables atomically so the existing jobs can keep running until reload.
for file in mac-break-alert mac-break-status mac-break-reminder.zsh mac-break-status-runner.zsh; do
  source="$stage/$file"
  [[ -f "$source" ]] || source="$SOURCE_DIR/$file"
  install -m 755 "$source" "$INSTALL_DIR/.$file.install"
  mv -f "$INSTALL_DIR/.$file.install" "$INSTALL_DIR/$file"
done
if [[ -n "$signing_identity" ]]; then
  print -r -- "$signing_identity" > "$SIGNING_PREFERENCE"
fi

for label in "${agents[@]}"; do
  plist="$AGENT_DIR/$label.plist"
  if launchctl print "$USER_DOMAIN/$label" >/dev/null 2>&1; then
    launchctl bootout "$USER_DOMAIN/$label"
  fi
  install -m 644 "$stage/$label.plist" "$plist"
  launchctl bootstrap "$USER_DOMAIN" "$plist"
  launchctl print "$USER_DOMAIN/$label" >/dev/null
done

print "Mac Break is installed and running. Your existing settings were preserved."
