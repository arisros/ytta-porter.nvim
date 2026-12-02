#!/usr/bin/env bash
# Unit tests for bin/porter: every external command is a dry run, see https://bach.sh
# Integration with a real tmux and nvim lives in tests/integration.sh.
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "$root/tests/vendor/bach.sh"
source "$root/bin/porter"

panes_fmt='#{pane_id}|#{@porter_nvim}|#{@porter_claude}|#{@porter_socket}'

# bach only mocks names that are not already defined as functions.
unmock() { unset -f "$@"; }

test-adopt-skips-nvim-of-live-claude() {
  unmock is_socket alive
  @mock tmux list-panes -t %1 -F "$panes_fmt" === @stdout '%2|/s/a.sock|%9' '%3|/s/b.sock|'
  @mocktrue is_socket /s/a.sock
  @mocktrue is_socket /s/b.sock
  @mocktrue alive %9
  adopt_editor %1
}
test-adopt-skips-nvim-of-live-claude-assert() {
  tmux set -p -t %1 @porter_editor %3
  tmux set -p -t %1 @porter_owned 0
  tmux set -p -t %3 @porter_claude %1
  tmux set -p -t %3 @porter_socket /s/b.sock
  printf '%s' %3
}

test-adopt-shares-nvim-of-live-claude-when-it-is-the-only-one() {
  unmock is_socket alive
  @mock tmux list-panes -t %1 -F "$panes_fmt" === @stdout '%2||%9|/s/a.sock'
  @mocktrue is_socket /s/a.sock
  @mocktrue alive %9
  adopt_editor %1
}
test-adopt-shares-nvim-of-live-claude-when-it-is-the-only-one-assert() {
  tmux set -p -t %1 @porter_editor %2
  tmux set -p -t %1 @porter_owned 0
  printf '%s' %2
}

test-shared-editor-is-found-while-owner-lives() {
  unmock opt alive
  @mock opt %1 @porter_editor === @stdout %2
  @mock opt %2 @porter_claude === @stdout %9
  @mock opt %1 @porter_owned === @stdout 0
  @mocktrue alive %2
  @mocktrue alive %9
  editor_of %1
}
test-shared-editor-is-found-while-owner-lives-assert() {
  printf '%s' %2
}

test-adopt-takes-nvim-of-dead-claude() {
  unmock is_socket alive
  @mock tmux list-panes -t %1 -F "$panes_fmt" === @stdout '%2|/s/a.sock|%9'
  @mocktrue is_socket /s/a.sock
  @mockfalse alive %9
  adopt_editor %1
}
test-adopt-takes-nvim-of-dead-claude-assert() {
  tmux set -p -t %1 @porter_editor %2
  tmux set -p -t %1 @porter_owned 0
  tmux set -p -t %2 @porter_claude %1
  tmux set -p -t %2 @porter_socket /s/a.sock
  printf '%s' %2
}

test-adopt-ignores-nvim-without-live-socket() {
  unmock is_socket
  @mock tmux list-panes -t %1 -F "$panes_fmt" === @stdout '%2||' '%3|/s/gone.sock|'
  @mockfalse is_socket ''
  @mockfalse is_socket /s/gone.sock
  adopt_editor %1 || echo none
}
test-adopt-ignores-nvim-without-live-socket-assert() {
  echo none
}

test-owned-editor-jumps-with-drop() {
  unmock opt remote
  @mock opt %1 @porter_owned === @stdout 1
  @mock remote
  show_in_editor %1 /s/a.sock /w/a.txt 4
}
test-owned-editor-jumps-with-drop-assert() {
  unmock remote
  remote /s/a.sock --remote-expr \
    "execute('silent! checktime | silent! drop +4 '..fnameescape('/w/a.txt')..' | normal! zz')"
}

test-user-editor-gets-reveal() {
  unmock opt remote
  @mock opt %1 @porter_owned === @stdout 0
  @mock remote
  show_in_editor %1 /s/u.sock /w/a.txt 4
}
test-user-editor-gets-reveal-assert() {
  unmock remote
  remote /s/u.sock --remote-expr \
    "luaeval('require(\"porter\").reveal(_A[1], _A[2])', ['/w/a.txt', 4])"
}

test-quote-in-file-name-stays-inside-the-string() {
  unmock opt remote
  @mock opt %1 @porter_owned === @stdout 0
  @mock remote
  show_in_editor %1 /s/u.sock "/w/it's.txt" 2
}
test-quote-in-file-name-stays-inside-the-string-assert() {
  unmock remote
  remote /s/u.sock --remote-expr \
    "luaeval('require(\"porter\").reveal(_A[1], _A[2])', ['/w/it''s.txt', 2])"
}

test-toggle-pane-from-editor-targets-its-claude() {
  unmock opt
  @mock opt %2 @porter_claude === @stdout %1
  @mock opt %1 @porter_follow === @stdout ''
  toggle pane %2
}
test-toggle-pane-from-editor-targets-its-claude-assert() {
  tmux set -p -t %1 @porter_follow off
  tmux display 'porter: following off (this pane)'
}

test-toggle-pane-turns-following-back-on() {
  unmock opt
  @mock opt %1 @porter_claude === @stdout ''
  @mock opt %1 @porter_follow === @stdout off
  toggle pane %1
}
test-toggle-pane-turns-following-back-on-assert() {
  tmux set -pu -t %1 @porter_follow
  tmux display 'porter: following on (this pane)'
}

test-coach-on-from-editor-sets-its-claude() {
  unmock opt
  @mock opt %2 @porter_claude === @stdout %1
  @mock opt %1 @porter_coach === @stdout on
  coach %2 on
}
test-coach-on-from-editor-sets-its-claude-assert() {
  tmux set -p -t %1 @porter_coach on
  tmux display 'porter: coach mode on, Claude suggests and you type'
}

test-guard-allows-when-coach-is-off() {
  unmock opt
  @mock opt %1 @porter_coach === @stdout ''
  @ignore cat
  TMUX_PANE=%1 guard
}
test-guard-allows-when-coach-is-off-assert() {
  :
}

test-guard-denies-edits-in-coach-mode() {
  unmock opt
  @mock opt %1 @porter_coach === @stdout on
  @ignore cat
  jq() { @real jq -c "$@"; }
  TMUX_PANE=%1 guard | @real jq -r .hookSpecificOutput.permissionDecision
}
test-guard-denies-edits-in-coach-mode-assert() {
  echo deny
}
