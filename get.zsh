#!/bin/zsh
set -euo pipefail

# One-line install: downloads the latest Mac Break release and runs its installer.
#   curl -fsSL https://raw.githubusercontent.com/Sebgrem/MacBreakReminder/main/get.zsh | zsh
readonly ARCHIVE_URL="${WALK_ARCHIVE_URL:-https://github.com/Sebgrem/MacBreakReminder/releases/latest/download/MacBreak.tar.gz}"

workdir=$(mktemp -d "${TMPDIR:-/tmp}/walk-get.XXXXXXXX")
trap 'rm -rf -- "$workdir"' EXIT

print "Downloading Mac Break…"
curl -fsSL "$ARCHIVE_URL" -o "$workdir/MacBreak.tar.gz"
tar -xzf "$workdir/MacBreak.tar.gz" -C "$workdir"
zsh "$workdir/MacBreak/install.zsh"
