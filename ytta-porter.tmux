#!/usr/bin/env bash
# tpm entry point. Keys are read from options so they can be changed or turned off ("" disables).

dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
bin="$dir/bin/ytta-porter"

key() {
  if [ -n "$(tmux show -gq "$1")" ]; then
    tmux show -gqv "$1"
  else
    printf '%s' "$2"
  fi
}

bind_if() {
  [ -n "$1" ] && tmux bind "$1" run-shell "$2"
}

bind_if "$(key @ytta-porter-key-open N)" "'$bin' open '#{pane_id}'"
bind_if "$(key @ytta-porter-key-coach G)" "'$bin' coach '#{pane_id}'"
