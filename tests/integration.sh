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
cc -o "$work/bin/agy" "$work/claude.c"
export PATH="$work/bin:$PATH"

T() { tmux -L porter-test "$@"; }
cleanup() { T kill-server 2>/dev/null; sleep 0.2; rm -rf "$work"; }
trap cleanup EXIT

T -f /dev/null new -d -s t -x 220 -y 50 -c "$work" "$work/bin/claude"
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

echo "# porter open: an editor beside the agent, and back"
"$root/bin/porter" open "$claude"
editor=$(opt "$claude" @porter_editor)
check "editor recorded" "$([ -n "$editor" ] && echo yes)" yes
check "editor owned" "$(opt "$claude" @porter_owned)" 1
check "editor is left of the agent" "$(T display -p -t "$editor" '#{pane_left}')" 0
"$root/bin/porter" open "$editor"
check "open from the editor goes to its agent" "$(T display -p '#{pane_id}')" "$claude"
"$root/bin/porter" open "$claude"
check "open from the agent goes to its editor" "$(T display -p '#{pane_id}')" "$editor"
T kill-pane -t "$editor"
T set -pu -t "$claude" @porter_editor

echo "# coach mode guard"
hook() { TMUX_PANE=$claude "$root/bin/porter" "$@"; }
check "guard silent when off" "$(echo '{}' | hook guard)" ""
"$root/bin/porter" coach "$claude" on >/dev/null
check "guard denies edits" "$(echo '{}' | hook guard | jq -r .hookSpecificOutput.permissionDecision)" deny
"$root/bin/porter" coach "$claude" off >/dev/null
check "coach off" "$(echo '{}' | hook guard)" ""

echo "# your own nvim with porter: announces its socket, finds the only Claude without ytta"
usock="$work/user.sock"
user=$(T split-window -h -b -d -t "$claude" -P -F '#{pane_id}' \
  nvim --listen "$usock" --cmd "set rtp^=$root" -c "lua require('porter').setup()" "$work/a.txt")
wait_for '[ -S "$usock" ]'
wait_for '[ "$(opt "$user" @porter_nvim)" = "$usock" ]' && ok "nvim announces its socket" || fail "nvim announces its socket"
TMUX_PANE=$user nvim --clean --headless --cmd "set rtp^=$root" \
  -c "lua require('porter.tmux').find(function(p) io.stdout:write(p or 'none') end)" -c 'qa!' >"$work/find.out" 2>&1
check "find pairs the only claude" "$(cat "$work/find.out")" "$claude"
check "user editor recorded" "$(opt "$claude" @porter_editor)" "$user"

echo "# with ytta: any agent ytta tracks, and prompts go through ytta send"
agy=$(T split-window -h -d -t "$claude" -P -F '#{pane_id}' "$work/bin/agy")
cat >"$work/bin/ytta" <<EOF
#!/bin/sh
case "\$1" in
list) printf '%s' '[{"pane":"$agy","agent":"agy","name":"billing","state":"idle"},{"pane":"%99","agent":"codex","name":"elsewhere","state":"idle"}]' ;;
send) cat > "$work/sent" ;;
esac
EOF
chmod +x "$work/bin/ytta"
T set -g @ytta_bin "$work/bin/ytta"
TMUX_PANE=$user nvim --clean --headless --cmd "set rtp^=$root" \
  -c "lua io.stdout:write(vim.inspect(vim.tbl_map(function(a) return a.agent end, require('porter.tmux').window_agents())))" \
  -c 'qa!' >"$work/agents.out" 2>&1
check "ytta's agents in this window only" "$(cat "$work/agents.out")" '{ "agy" }'
TMUX_PANE=$user nvim --clean --headless --cmd "set rtp^=$root" \
  -c "lua require('porter.tmux').send('$agy', '@a.txt#L1-2 why?')" -c 'qa!'
check "prompt sent through ytta" "$(cat "$work/sent" 2>/dev/null)" "@a.txt#L1-2 why?"
T set -gu @ytta_bin

echo "# on_edit: ytta reports an agent's edit"
edit() { nv "$usock" "luaeval('require(\"porter\").on_edit(_A)', {'file': '$1', 'line': $2, 'agent': '▲ agy', 'label': '▲ agy · t · main', 'move': $3})" >/dev/null; }
edit "$work/b.txt" 3 v:true
wait_for '[ "$(nv "$usock" "expand(\"%:t\") .. \":\" .. line(\".\")")" = b.txt:3 ]' && ok "followed agent moves the cursor" || fail "followed agent moves the cursor"
wait_for '[ -n "$(nv "$usock" "&l:winbar")" ]'
case "$(nv "$usock" "&l:winbar")" in *"b.txt:3  ▲ agy"*) ok "winbar names the file and the agent" ;; *) fail "winbar: $(nv "$usock" "&l:winbar")" ;; esac
edit "$work/a.txt" 2 v:false
wait_for '[ "$(nv "$usock" "len(getqflist())")" = 2 ]' && ok "every edit in the quickfix list" || fail "every edit in the quickfix list"
check "a queued edit leaves the cursor" "$(nv "$usock" 'expand("%:t") .. ":" .. line(".")')" "b.txt:3"
case "$(nv "$usock" "&l:winbar")" in *"queued"*) ok "winbar says queued" ;; *) fail "winbar: $(nv "$usock" "&l:winbar")" ;; esac
nvim --server "$usock" --remote-send 'i' 2>/dev/null
wait_for '[ "$(nv "$usock" "mode()")" = i ]'
edit "$work/a.txt" 4 v:true
sleep 0.3
check "never moves while you type" "$(nv "$usock" 'mode()') $(nv "$usock" 'line(".")')" "i 3"
nvim --server "$usock" --remote-send '<Esc>' 2>/dev/null
wait_for '[ "$(nv "$usock" "mode()")" = n ]'
nv "$usock" 'execute("Porter edits agy")' >/dev/null
check ":Porter edits lists them" "$(nv "$usock" 'getqflist({"title": 1}).title') $(nv "$usock" 'len(getqflist())')" "ytta edits: agy 3"

echo "# spawn starts claude on the right with the prompt"
T kill-pane -t "$claude"
T kill-pane -t "$agy"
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
