#!/usr/bin/env bash
# Drives bin/porter and the nvim side against a private tmux server. Never touches the live one.
# shellcheck disable=SC2034 # variables read inside wait_for eval strings
set -u

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
work="$(mktemp -d)"
export TMPDIR="$work/tmp"
mkdir -p "$TMPDIR" "$work/bin" "$work/xdg"
export XDG_CONFIG_HOME="$work/xdg" XDG_DATA_HOME="$work/xdg" XDG_STATE_HOME="$work/xdg"
export NVIM_APPNAME=porter-test
# tmux names a pane after the binary's own name, and macOS kills a copied /bin/cat, so build one.
printf '#include <stdio.h>\nint main(void){int c;while((c=getchar())!=EOF){putchar(c);fflush(stdout);}return 0;}\n' >"$work/claude.c"
cc -o "$work/bin/claude" "$work/claude.c" || { echo "need a C compiler for the fake claude"; exit 1; }
export PATH="$work/bin:$PATH"

T() { tmux -L porter-test "$@"; }
cleanup() { T kill-server 2>/dev/null; rm -rf "$work"; }
trap cleanup EXIT

T -f /dev/null new -d -s t -x 220 -y 50 -c "$work"
T set -g pane-border-status top
sock_path=$(T display -p '#{socket_path}')
export TMUX="$sock_path,0,0"
unset TMUX_PANE CLAUDE_CODE_SSE_PORT

failures=0
ok() { echo "ok   $1"; }
fail() { echo "FAIL $1"; failures=$((failures + 1)); }
check() { if [ "$2" = "$3" ]; then ok "$1"; else fail "$1: got '$2', want '$3'"; fi; }
opt() { T show -pqv -t "$1" "$2"; }
wait_for() { for _ in $(seq 50); do eval "$1" && return 0; sleep 0.1; done; return 1; }
nv() { nvim --server "$1" --remote-expr "$2" 2>/dev/null; }

claude=$(T display -p -t t '#{pane_id}')
printf 'one\ntwo\nthree\nfour\nfive\n' >"$work/a.txt"
printf 'alpha\nbravo\ncharlie\n' >"$work/b.txt"

hook() { TMUX_PANE=$claude "$root/bin/porter" "$@"; }
edit_json() { jq -nc --arg f "$1" --arg s "$2" --arg cwd "$work" \
  '{hook_event_name:"PostToolUse", tool_name:"Edit", cwd:$cwd, tool_input:{file_path:$f, new_string:$s}}'; }

echo "# Claude first: an edit spawns an owned editor on the left"
edit_json "$work/a.txt" "four" | hook follow
editor=$(opt "$claude" @porter_editor)
sock=$(opt "$editor" @porter_socket)
check "editor recorded" "$([ -n "$editor" ] && echo yes)" yes
check "editor owned" "$(opt "$claude" @porter_owned)" 1
check "editor points back" "$(opt "$editor" @porter_claude)" "$claude"
check "editor is left of claude" "$(T display -p -t "$editor" '#{pane_left}')" 0
wait_for '[ "$(nv "$sock" "line(\".\")")" = 4 ]' && ok "cursor on edited line" || fail "cursor on edited line"

echo "# second edit reuses the editor"
edit_json "$work/b.txt" "charlie" | hook follow
check "no second editor" "$(T list-panes -t t | wc -l | tr -d ' ')" 2
wait_for '[ "$(nv "$sock" "expand(\"%:t\")")" = b.txt ]' && ok "editor switched file" || fail "editor switched file"
check "last file recorded" "$(opt "$claude" @porter_last_file)" "$work/b.txt"

echo "# a second claude in the window shares the editor"
claude2=$(T split-window -h -d -t "$claude" -P -F '#{pane_id}')
edit_json "$work/a.txt" "two" | TMUX_PANE=$claude2 "$root/bin/porter" follow
check "no third pane" "$(T list-panes -t t | wc -l | tr -d ' ')" 3
check "second claude uses the same editor" "$(opt "$claude2" @porter_editor)" "$editor"
wait_for '[ "$(nv "$sock" "expand(\"%:t\")")" = a.txt ]' && ok "shared editor follows the second claude" || fail "shared editor follows the second claude"

echo "# the first claude ends: the editor stays and passes to the second"
echo '{"hook_event_name":"SessionEnd","reason":"exit"}' | hook follow
check "editor survives" "$(T display -p -t "$editor" '#{pane_id}' 2>/dev/null)" "$editor"
check "editor handed over" "$(opt "$editor" @porter_claude)" "$claude2"
check "second claude now owns it" "$(opt "$claude2" @porter_owned)" 1
edit_json "$work/b.txt" "charlie" | hook follow
check "first claude back as a sharer" "$(opt "$claude" @porter_editor)" "$editor"
echo '{"hook_event_name":"SessionEnd","reason":"exit"}' | TMUX_PANE=$claude2 "$root/bin/porter" follow
check "editor handed back" "$(opt "$editor" @porter_claude)" "$claude"
T kill-pane -t "$claude2"

echo "# coach mode guard"
check "guard silent when off" "$(echo '{}' | hook guard)" ""
"$root/bin/porter" coach "$editor" on >/dev/null
check "coach set on the claude pane via editor" "$(opt "$claude" @porter_coach)" on
check "guard denies edits" "$(echo '{}' | hook guard | jq -r .hookSpecificOutput.permissionDecision)" deny
"$root/bin/porter" coach "$claude" off >/dev/null
check "coach off" "$(echo '{}' | hook guard)" ""

echo "# claude started inside nvim is ignored"
edit_json "$work/a.txt" "one" | CLAUDE_CODE_SSE_PORT=1 hook follow
check "sse port skips" "$(opt "$claude" @porter_last_file)" "$work/b.txt"

echo "# session end closes the owned editor"
echo '{"hook_event_name":"SessionEnd","reason":"exit"}' | hook follow
wait_for '[ "$(T list-panes -t t | wc -l | tr -d " ")" = 1 ]' && ok "owned editor closed" || fail "owned editor closed"
check "pair cleared" "$(opt "$claude" @porter_editor)" ""

echo "# porter open reopens at the last file"
TMUX_PANE=$claude "$root/bin/porter" open "$claude"
editor=$(opt "$claude" @porter_editor)
sock=$(opt "$editor" @porter_socket)
wait_for '[ "$(nv "$sock" "expand(\"%:t\")")" = b.txt ]' && ok "open at last file" || fail "open at last file"
echo '{"hook_event_name":"SessionEnd","reason":"exit"}' | hook follow
wait_for '[ "$(T list-panes -t t | wc -l | tr -d " ")" = 1 ]'

echo "# editor first: the user's own nvim, paired from nvim"
usock="$work/user.sock"
user=$(T split-window -h -b -d -t "$claude" -P -F '#{pane_id}' \
  nvim --listen "$usock" --cmd "set rtp^=$root" -c "lua require('porter').setup()" "$work/a.txt")
wait_for '[ -S "$usock" ]'
wait_for '[ "$(opt "$user" @porter_nvim)" = "$usock" ]' && ok "nvim announces its socket" || fail "nvim announces its socket"
T respawn-pane -k -t "$claude" "$work/bin/claude"
wait_for '[ "$(T display -p -t "$claude" "#{pane_current_command}")" = claude ]'
TMUX_PANE=$user nvim --clean --headless --listen "$work/h.sock" --cmd "set rtp^=$root" \
  -c "lua require('porter.tmux').find(function(p) io.stdout:write(p or 'none') end)" -c 'qa!' >"$work/find.out" 2>&1
check "find pairs the only claude" "$(cat "$work/find.out")" "$claude"
check "pair not owned" "$(opt "$claude" @porter_owned)" 0
check "user editor recorded" "$(opt "$claude" @porter_editor)" "$user"
nv "$usock" 'execute("normal! 2G")' >/dev/null
T set -p -t "$user" @porter_socket "$usock"
edit_json "$work/a.txt" "five" | hook follow
check "no follower spawned" "$(T list-panes -t t | wc -l | tr -d ' ')" 2
wait_for '[ "$(nv "$usock" "line(\".\")")" = 5 ]' && ok "user nvim jumps in normal mode" || fail "user nvim jumps in normal mode"
nvim --server "$usock" --remote-send 'i' 2>/dev/null
wait_for '[ "$(nv "$usock" "mode()")" = i ]'
edit_json "$work/a.txt" "two" | hook follow
sleep 0.3
check "user nvim left alone while typing" "$(nv "$usock" 'mode()') $(nv "$usock" 'line(".")')" "i 5"
nvim --server "$usock" --remote-send '<Esc>' 2>/dev/null
echo '{"hook_event_name":"SessionEnd","reason":"exit"}' | hook follow
check "user editor survives session end" "$(T display -p -t "$user" '#{pane_id}' 2>/dev/null)" "$user"

echo "# claude first with an nvim already in the window: adopt it, no split"
edit_json "$work/b.txt" "bravo" | hook follow
check "adopted, no follower spawned" "$(T list-panes -t t | wc -l | tr -d ' ')" 2
check "adopted editor recorded" "$(opt "$claude" @porter_editor)" "$user"
check "adopted editor not owned" "$(opt "$claude" @porter_owned)" 0
wait_for '[ "$(nv "$usock" "expand(\"%:t\")")" = b.txt ]' && ok "adopted nvim opens the file" || fail "adopted nvim opens the file"
echo '{"hook_event_name":"SessionEnd","reason":"exit"}' | hook follow
check "adopted editor survives session end" "$(T display -p -t "$user" '#{pane_id}' 2>/dev/null)" "$user"

echo "# send pastes the question into the claude pane"
T respawn-pane -k -t "$claude" "'$work/bin/claude' > '$work/claude.log'"
wait_for '[ "$(T display -p -t "$claude" "#{pane_current_command}")" = claude ]'
TMUX_PANE=$user nvim --clean --headless --cmd "set rtp^=$root" \
  -c "lua require('porter.tmux').send('$claude', '@a.txt#L1-2 why?')" -c 'sleep 300m' -c 'qa!'
wait_for 'grep -q "@a.txt#L1-2 why?" "$work/claude.log"' && ok "question delivered" || fail "question delivered"

echo "# spawn starts claude on the right with the prompt"
T kill-pane -t "$claude"
TMUX_PANE=$user nvim --clean --headless --cmd "set rtp^=$root" \
  -c "lua require('porter.config').setup({ claude_cmd = [[sh -c 'printf %s \"\$0\" > $work/spawn.log; exec $work/bin/claude']] })" \
  -c "lua io.stdout:write(require('porter.tmux').spawn('@a.txt#L1-1 hi') or 'none')" -c 'qa!' >"$work/spawn.out" 2>&1
new=$(cat "$work/spawn.out")
wait_for '[ -s "$work/spawn.log" ]'
check "prompt passed to claude" "$(cat "$work/spawn.log")" "@a.txt#L1-1 hi"
check "claude is right of editor" "$([ "$(T display -p -t "$new" '#{pane_left}')" -gt 0 ] && echo yes)" yes
check "spawned claude paired" "$(opt "$user" @porter_claude)" "$new"

echo
if [ "$failures" -gt 0 ]; then
  echo "$failures failure(s)"
  exit 1
fi
echo "all passed"
