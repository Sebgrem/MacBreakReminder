#!/bin/zsh
set -euo pipefail

# Builds dist/MacBreak.tar.gz: universal (Apple Silicon + Intel) binaries and the files
# install.zsh needs, so a Mac without developer tools can install with get.zsh.
readonly SOURCE_DIR="${0:A:h}"
readonly DIST_DIR="$SOURCE_DIR/dist"
readonly MINIMUM_MACOS=13.0

stage=$(mktemp -d "${TMPDIR:-/tmp}/walk-release.XXXXXXXX")
trap 'rm -rf -- "$stage"' EXIT
package="$stage/MacBreak"
mkdir -p "$package/prebuilt"

build() {
  local name=$1; shift
  local slices=()
  for arch in arm64 x86_64; do
    swiftc -O -target "$arch-apple-macos$MINIMUM_MACOS" "$@" -o "$stage/$name-$arch"
    slices+="$stage/$name-$arch"
  done
  lipo -create "${slices[@]}" -output "$package/prebuilt/$name"
}

build mac-break-alert -framework AppKit -framework Speech -framework AVFoundation \
  -Xlinker -sectcreate -Xlinker __TEXT -Xlinker __info_plist -Xlinker "$SOURCE_DIR/walk-alert-info.plist" \
  "$SOURCE_DIR/mac-break-config.swift" "$SOURCE_DIR/mac-break-alert.swift"
build mac-break-status -framework AppKit "$SOURCE_DIR/mac-break-config.swift" "$SOURCE_DIR/mac-break-status.swift"

# Apple Silicon only runs signed code: an ad-hoc signature is enough for a local install.
codesign --force --sign - --identifier com.mac.break-reminder.alert "$package/prebuilt/mac-break-alert"
codesign --force --sign - --identifier com.mac.break-reminder.status "$package/prebuilt/mac-break-status"
for binary in "$package"/prebuilt/*; do
  codesign --verify --strict "$binary"
  lipo "$binary" -verify_arch arm64 x86_64
done

for file in install.zsh mac-break-reminder.zsh mac-break-status-runner.zsh timing.conf README.md; do
  cp "$SOURCE_DIR/$file" "$package/$file"
done

mkdir -p "$DIST_DIR"
tar -czf "$DIST_DIR/MacBreak.tar.gz" -C "$stage" MacBreak
print "Built $DIST_DIR/MacBreak.tar.gz"
