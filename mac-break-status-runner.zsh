#!/bin/zsh

# Relance la barre de statut après chaque mise à jour de son binaire.
readonly STATUS_APP="${0:A:h}/mac-break-status"

while true; do
  checksum=$(cksum "$STATUS_APP" 2>/dev/null) || exit 1
  "$STATUS_APP" &
  integer status_pid=$!

  while kill -0 "$status_pid" 2>/dev/null; do
    sleep 2
    current_checksum=$(cksum "$STATUS_APP" 2>/dev/null) || break
    if [[ "$current_checksum" != "$checksum" ]]; then
      kill "$status_pid" 2>/dev/null
      break
    fi
  done

  wait "$status_pid" 2>/dev/null
  sleep 1
done
