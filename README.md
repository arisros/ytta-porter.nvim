# porter.nvim

Pair Claude Code with nvim in tmux: code on the left, Claude on the right.

- **Claude first**: when Claude edits a file, an nvim pane opens on its left at the changed line, and follows every later edit.
- **Editor first**: ask about the function under the cursor and porter sends it to the Claude in this window, or starts one on the right.
- **Coach mode**: Claude suggests, you type. A hook blocks Claude's file edits while it is on.

Named after the porters on Rinjani, who carry the load beside you so you can keep your eyes on the trail.

```mermaid
flowchart TB
  N["nvim (left)"] -->|"Porter ask / do / suggest: @file#L10-30 + prompt"| C["Claude Code (right)"]
  C -->|"PostToolUse hook: open file at changed line"| N
  C -->|"PreToolUse hook in coach mode: deny edit"| C
```

## Requirements

- tmux 3.2 or newer, nvim 0.11 or newer, `jq`, Claude Code
- A treesitter parser for the language, for function scope (falls back to the cursor line)

## Install

Three parts, one repo.

**nvim** (lazy.nvim):

```lua
{
  "arisros/porter.nvim",
  opts = {},
  keys = {
    { "<leader>aq", "<Cmd>Porter ask<CR>", mode = { "n", "x" }, desc = "Ask Claude about this" },
    { "<leader>ai", "<Cmd>Porter do<CR>", mode = { "n", "x" }, desc = "Have Claude change this" },
    { "<leader>ah", "<Cmd>Porter suggest<CR>", mode = { "n", "x" }, desc = "Suggest, I type it" },
    { "<leader>ak", "<Cmd>Porter check<CR>", mode = { "n", "x" }, desc = "Check what I typed" },
    { "<leader>aH", "<Cmd>Porter coach<CR>", desc = "Toggle coach mode" },
    { "<leader>ap", "<Cmd>Porter focus<CR>", desc = "Go to Claude" },
  },
}
```

**Claude Code** (the hooks):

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
| `:Porter ask [question]` | Explain the scope. Claude is told not to edit. |
| `:Porter do [fix\|refactor\|diagnostics\|tests\|custom]` | Have Claude change the scope. `diagnostics` attaches the LSP messages in range. |
| `:Porter suggest [hint\|steps\|snippet]` | Coaching: a hint, the steps, or a snippet to type yourself. |
| `:Porter check` | Review what you typed in the scope. |
| `:Porter coach [on\|off]` | Toggle coach mode on the paired Claude. |
| `:Porter focus` | Jump to the paired Claude pane. |

Scope is the visual selection or command range, else the function or method around the cursor, else the cursor line. It reaches Claude as `@path#Lstart-end`.

Which Claude: the one paired with this pane, else the only Claude in the tmux window, else a picker. With none, porter starts `claude` on the right with your prompt as its first message.

## tmux keys

| Key | Option | Does |
|---|---|---|
| `prefix N` | `@porter-key-open` | From Claude: open or focus its editor. From the editor: jump to Claude. |
| `prefix G` | `@porter-key-coach` | Toggle coach mode |
| `prefix F` | `@porter-key-follow` | Toggle following for this Claude pane |
| `prefix C-f` | `@porter-key-follow-global` | Toggle following everywhere |

Set an option to `""` to leave that key unbound. `@porter_editor_size` (default `50%`) sizes the editor pane.

## Behaviour worth knowing

- An editor porter opened for Claude closes when that Claude session ends. An nvim you opened yourself is never closed and its cursor is never moved; its buffers just reload.
- Claude started inside nvim (claudecode.nvim) is ignored by the hooks, since it already shows edits there.
- Coach mode blocks `Edit`, `Write`, `MultiEdit` and `NotebookEdit`. It does not block file writes made through `Bash`; the prompt asks Claude not to.

## Options

```lua
require("porter").setup({
  claude_cmd = "claude",
  claude_size = "40%",
  autoreload = true,
  ask_prefix = "Explain only, do not edit files.",
  -- coach_prefix, coach_levels, check_prompt, presets: see lua/porter/config.lua
})
```

## Development

```sh
make test   # lua unit tests, bach unit tests for bin/porter, then the tmux integration suite (-L porter-test)
```

`tests/porter.test.sh` uses [bach](https://bach.sh), vendored at `tests/vendor/bach.sh` (v0.7.2, MPL-2.0 or GPL-3.0), and needs bash 4.3 or newer. Every external command there is a dry run, so it checks which `tmux` and `nvim` calls `bin/porter` would make. The integration suite never talks to your running tmux server, and builds a fake `claude` with `cc`.
