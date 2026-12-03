#!/usr/bin/env bash
# Unit tests for bin/ytta-porter: every external command is a dry run, see https://bach.sh
# Integration with a real tmux and nvim lives in tests/integration.sh.
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "$root/tests/vendor/bach.sh"
source "$root/bin/ytta-porter"

# bach only mocks names that are not already defined as functions.
unmock() { unset -f "$@"; }

test-shared-editor-is-found-while-owner-lives() {
  unmock opt alive
  @mock opt %1 @ytta_porter_editor === @stdout %2
  @mock opt %2 @ytta_porter_agent === @stdout %9
  @mock opt %1 @ytta_porter_owned === @stdout 0
  @mocktrue alive %2
  @mocktrue alive %9
  editor_of %1
}
test-shared-editor-is-found-while-owner-lives-assert() {
  printf '%s' %2
}

test-open-from-editor-jumps-to-its-agent() {
  unmock opt alive
  @mock opt %2 @ytta_porter_agent === @stdout %1
  @mocktrue alive %1
  open %2
}
test-open-from-editor-jumps-to-its-agent-assert() {
  tmux select-pane -t %1
}

test-open-from-agent-focuses-its-editor() {
  unmock opt alive editor_of
  @mock opt %1 @ytta_porter_agent === @stdout ''
  @mockfalse alive ''
  @mock editor_of %1 === @stdout %2
  open %1
}
test-open-from-agent-focuses-its-editor-assert() {
  tmux select-pane -t %2
}

test-coach-on-from-editor-sets-its-claude() {
  unmock opt
  @mock opt %2 @ytta_porter_agent === @stdout %1
  @mock opt %1 @ytta_porter_coach === @stdout on
  coach %2 on
}
test-coach-on-from-editor-sets-its-claude-assert() {
  tmux set -p -t %1 @ytta_porter_coach on
  tmux display 'ytta-porter: coach mode on, Claude suggests and you type'
}

test-guard-allows-when-coach-is-off() {
  unmock opt
  @mock opt %1 @ytta_porter_coach === @stdout ''
  @ignore cat
  TMUX_PANE=%1 guard
}
test-guard-allows-when-coach-is-off-assert() {
  :
}

test-guard-denies-edits-in-coach-mode() {
  unmock opt
  @mock opt %1 @ytta_porter_coach === @stdout on
  @ignore cat
  jq() { @real jq -c "$@"; }
  TMUX_PANE=%1 guard | @real jq -r .hookSpecificOutput.permissionDecision
}
test-guard-denies-edits-in-coach-mode-assert() {
  echo deny
}
