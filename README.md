# porter.nvim

The nvim client for [ytta](https://github.com/arisros/ytta): talk to the coding agents in your tmux window from the code you are reading, and review what they change as they change it.

- **Editor first**: ask about the function under the cursor and porter sends it to an agent in this window (Claude, Codex, Antigravity, opencode, any agent ytta tracks), or starts Claude on the right.
- **Agent first**: ytta's editor follow opens each file an agent edits in this nvim, at the changed line, and porter keeps a review list of every edit by agent.
- **Coach mode**: Claude suggests, you type. A hook blocks Claude's file edits while it is on.

Named after the porters on Rinjani, who carry the load beside you so you can keep your eyes on the trail.

```mermaid
flowchart TB
  N["nvim + porter (left)"] -->|"Porter ask / do / suggest: ytta send @file#L10-30 + prompt"| A["agent (right)"]
  A -->|"hook"| Y["ytta"]
  Y -->|"editor follow: porter.on_edit(file, line, agent)"| N
  A -->|"Claude PreToolUse in coach mode: deny edit"| A
```

## Requirements

- tmux 3.2 or newer, nvim 0.11 or newer, `jq`
- [ytta](https://github.com/arisros/ytta) 0.10 or newer, for agents other than Claude and for opening their edits. Without it porter finds Claude panes by their process name and edits do not open
- A treesitter parser for the language, for function scope (falls back to the cursor line)

## Install

**nvim** (lazy.nvim):

```lua
{
  "arisros/porter.nvim",
  opts = {},
  keys = {
    { "<leader>aq", "<Cmd>Porter ask<CR>", mode = { "n", "x" }, desc = "Ask the agent about this" },
    { "<leader>ai", "<Cmd>Porter do<CR>", mode = { "n", "x" }, desc = "Have the agent change this" },
    { "<leader>ah", "<Cmd>Porter suggest<CR>", mode = { "n", "x" }, desc = "Suggest, I type it" },
    { "<leader>ak", "<Cmd>Porter check<CR>", mode = { "n", "x" }, desc = "Check what I typed" },
    { "<leader>ae", "<Cmd>Porter edits<CR>", desc = "Review the agents' edits" },
    { "<leader>aH", "<Cmd>Porter coach<CR>", desc = "Toggle coach mode" },
    { "<leader>ap", "<Cmd>Porter focus<CR>", desc = "Go to the agent" },
  },
}
```

**ytta** (the hooks for every agent, and editor follow): see its README, then `prefix F` in an agent's pane.

**Claude Code** (only for coach mode):

```sh
claude plugin marketplace add arisros/porter.nvim
claude plugin install porter@porter
```

**tmux** (optional keys, with tpm):

```tmux
set -g @plugin 'arisros/porter.nvim'
```

## Commands

| Command | Does |
|---|---|
| `:Porter ask [question]` | Explain the scope. The agent is told not to edit. |
| `:Porter do [fix\|refactor\|diagnostics\|tests\|custom]` | Have the agent change the scope. `diagnostics` attaches the LSP messages in range. |
| `:Porter suggest [hint\|steps\|snippet]` | Coaching: a hint, the steps, or a snippet to type yourself. |
| `:Porter check` | Review what you typed in the scope. |
| `:Porter edits [agent]` | The edits ytta reported, in the quickfix list, only one agent's when named. |
| `:Porter coach [on\|off]` | Toggle coach mode on the paired Claude. |
| `:Porter focus` | Jump to the paired agent. |

Scope is the visual selection or command range, else the function or method around the cursor, else the cursor line. It reaches the agent as `@path#Lstart-end`.

Which agent: the one paired with this pane, else the only agent in the tmux window, else a picker. With ytta that is any agent it tracks and the prompt goes through `ytta send`; without it, Claude panes only. With none, porter starts `claude` on the right with your prompt as its first message.

## Reviewing edits

With ytta's editor follow on, each edit reaches porter as `on_edit`:

- the agent you focused last moves the cursor to the changed line, never while you type or while another buffer has unsaved changes (`follow = "notify"` never moves it)
- the winbar names the file and the agent, `calc.go:30  ▲ agy`, and turns red when an agent changed a file you have unsaved edits in
- every edit goes to the `ytta edits` quickfix list with the agent, session and branch; `:Porter edits agy` shows one agent's

## tmux keys

| Key | Option | Does |
|---|---|---|
| `prefix N` | `@porter-key-open` | From an agent: open or focus its editor. From the editor: jump to the agent. |
| `prefix G` | `@porter-key-coach` | Toggle coach mode |

Set an option to `""` to leave that key unbound. `@porter_editor_size` (default `50%`) sizes the editor pane. Following edits is ytta's `prefix F`.

## Upgrading from porter's own follow

porter used to open Claude's edits through its own hooks. ytta does that now, for every agent:

1. Install ytta and turn on editor follow (`prefix F`, or `set -g @ytta-editor-follow on`).
2. Update the Claude plugin (`claude plugin update porter@porter`): it now only installs the coach mode guard.
3. Drop `@porter_follow`, `@porter-key-follow` and `@porter-key-follow-global` from your tmux.conf; `prefix F` belongs to ytta.

## Behaviour worth knowing

- An nvim you opened yourself is never closed; ytta adopts it as the window's editor.
- Coach mode blocks `Edit`, `Write`, `MultiEdit` and `NotebookEdit` in Claude Code. It does not block file writes made through `Bash`; the prompt asks Claude not to. Other agents have no such hook.

## Options

```lua
require("porter").setup({
  claude_cmd = "claude",
  claude_size = "40%",
  autoreload = true,
  follow = "open",
  ytta_cmd = nil,
  ask_prefix = "Explain only, do not edit files.",
  -- coach_prefix, coach_levels, check_prompt, presets: see lua/porter/config.lua
})
```

## Development

```sh
make test   # lua unit tests, bach unit tests for bin/porter, then the tmux integration suite (-L porter-test)
```

`tests/porter.test.sh` uses [bach](https://bach.sh), vendored at `tests/vendor/bach.sh` (v0.7.2, MPL-2.0 or GPL-3.0), and needs bash 4.3 or newer. Every external command there is a dry run, so it checks which `tmux` and `nvim` calls `bin/porter` would make. The integration suite never talks to your running tmux server, builds fake agents with `cc`, and stands in a fake `ytta` for the agent list and `ytta send`.
