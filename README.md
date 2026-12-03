<h1 align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/img/logo-lockup-dark.svg">
    <img alt="ytta-porter" src="docs/img/logo-lockup-light.svg" width="300">
  </picture>
</h1>

<p align="center">The nvim client for <a href="https://github.com/arisros/ytta">ytta</a>: talk to the coding agents in your tmux window from the code you are reading, and review what they change as they change it.</p>

<p align="center">
  <a href="https://github.com/arisros/ytta-porter.nvim/actions/workflows/ci.yml"><img src="https://github.com/arisros/ytta-porter.nvim/actions/workflows/ci.yml/badge.svg" alt="CI"></a>
  <a href="https://github.com/arisros/ytta-porter.nvim/releases"><img src="https://img.shields.io/github/v/release/arisros/ytta-porter.nvim?sort=semver" alt="Release"></a>
  <img src="https://img.shields.io/badge/nvim-0.11%2B-57a143" alt="nvim 0.11+">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-blue.svg" alt="MIT"></a>
</p>

- **Editor first**: ask about the function under the cursor and ytta-porter sends it to an agent in this window (Claude Code, Codex, Gemini CLI, Antigravity, opencode, any agent ytta tracks), or starts the agent you picked on the right.
- **Agent first**: ytta's editor follow opens each file an agent edits in this nvim, at the changed line, and ytta-porter keeps a review list of every edit by agent.
- **Coach mode**: Claude suggests, you type. A hook blocks Claude's file edits while it is on.

Named after the porters on Rinjani, who carry the load beside you so you can keep your eyes on the trail. The logo is ytta's panes hung from a porter's bamboo pole, its ends the `<` `>` of the code you carry back and forth.

```mermaid
flowchart TB
  N["nvim + ytta-porter (left)"] -->|"ask / do / suggest: ytta send @file#L10-30 + prompt"| A["agent (right)"]
  A -->|"hook"| Y["ytta"]
  Y -->|"editor follow: ytta_porter.on_edit"| N
```

## Requirements

- tmux 3.2 or newer, nvim 0.11 or newer, `jq`
- [ytta](https://github.com/arisros/ytta) 0.10 or newer, for agents other than Claude and for opening their edits. Without it ytta-porter finds Claude panes by their process name and edits do not open
- A treesitter parser for the language, for function scope (falls back to the cursor line)

## Install

**nvim** (lazy.nvim):

```lua
{
  "arisros/ytta-porter.nvim",
  version = "*",
  opts = {},
  keys = {
    { "<leader>aq", "<Cmd>YttaPorter ask<CR>", mode = { "n", "x" }, desc = "Ask the agent about this" },
    { "<leader>ai", "<Cmd>YttaPorter do<CR>", mode = { "n", "x" }, desc = "Have the agent change this" },
    { "<leader>ah", "<Cmd>YttaPorter suggest<CR>", mode = { "n", "x" }, desc = "Suggest, I type it" },
    { "<leader>ak", "<Cmd>YttaPorter check<CR>", mode = { "n", "x" }, desc = "Check what I typed" },
    { "<leader>ae", "<Cmd>YttaPorter edits<CR>", desc = "Review the agents' edits" },
    { "<leader>aa", "<Cmd>YttaPorter agent<CR>", desc = "Pick the agent to start" },
    { "<leader>aH", "<Cmd>YttaPorter coach<CR>", desc = "Toggle coach mode" },
    { "<leader>ap", "<Cmd>YttaPorter focus<CR>", desc = "Go to the agent" },
  },
}
```

**ytta** (the hooks for every agent, and editor follow): see its README, then `prefix F` in an agent's pane.

**Claude Code** (only for coach mode):

```sh
claude plugin marketplace add arisros/ytta-porter.nvim
claude plugin install ytta-porter@ytta-porter
```

**tmux** (optional keys, with tpm):

```tmux
set -g @plugin 'arisros/ytta-porter.nvim'
```

## Commands

| Command | Does |
|---|---|
| `:YttaPorter ask [question]` | Explain the scope. The agent is told not to edit. |
| `:YttaPorter do [fix\|refactor\|diagnostics\|tests\|custom]` | Have the agent change the scope. `diagnostics` attaches the LSP messages in range. |
| `:YttaPorter suggest [hint\|steps\|snippet]` | Coaching: a hint, the steps, or a snippet to type yourself. |
| `:YttaPorter check` | Review what you typed in the scope. |
| `:YttaPorter edits [agent]` | The edits ytta reported, in the quickfix list, only one agent's when named. |
| `:YttaPorter agent [name]` | Pick the agent to start when a window has none; saved for next time. |
| `:YttaPorter coach [on\|off]` | Toggle coach mode on the paired Claude. |
| `:YttaPorter focus` | Jump to the paired agent. |

Scope is the visual selection or command range, else the function or method around the cursor, else the cursor line. It reaches the agent as `@path#Lstart-end`.

Which agent: the one paired with this pane, else the only agent in the tmux window, else a picker. With ytta that is any agent it tracks and the prompt goes through `ytta send`; without it, Claude panes only.

## Starting an agent

When the window has no agent, ytta-porter starts one on the right: `agent` from your config, else the one you picked last, else it asks once (only agents whose command is installed are offered) and remembers the answer. `:YttaPorter agent` changes it.

Claude Code and Codex take the first prompt as an argument. The others get it through `ytta send` as soon as ytta sees their session begin, so they need ytta and its hooks for that agent.

## Reviewing edits

With ytta's editor follow on, each edit reaches ytta-porter as `on_edit`:

- the agent you focused last moves the cursor to the changed line, never while you type or while another buffer has unsaved changes (`follow = "notify"` never moves it)
- the winbar names the file and the agent, `calc.go:30  ▲ agy`, and turns red when an agent changed a file you have unsaved edits in
- every edit goes to the `ytta edits` quickfix list with the agent, session and branch; `:YttaPorter edits agy` shows one agent's

## tmux keys

| Key | Option | Does |
|---|---|---|
| `prefix N` | `@ytta-porter-key-open` | From an agent: open or focus its editor. From the editor: jump to the agent. |
| `prefix G` | `@ytta-porter-key-coach` | Toggle coach mode |

Set an option to `""` to leave that key unbound. `@ytta-porter-editor-size` (default `50%`) sizes the editor pane. Following edits is ytta's `prefix F`.

## Upgrading from porter.nvim

Everything was renamed, and following edits moved to ytta:

| Before | Now |
|---|---|
| `arisros/porter.nvim`, `require("porter")` | `arisros/ytta-porter.nvim`, `require("ytta_porter")` |
| `:Porter …` | `:YttaPorter …` |
| `claude_cmd`, `claude_size` | `agents`, `agent`, `agent_size` |
| `porter@porter` (Claude plugin) | `ytta-porter@ytta-porter`, coach mode only |
| `@porter-key-open`, `@porter-key-coach`, `@porter_editor_size` | `@ytta-porter-key-open`, `@ytta-porter-key-coach`, `@ytta-porter-editor-size` |
| `@porter_follow`, `@porter-key-follow`, `@porter-key-follow-global`, `prefix F` | gone: ytta's editor follow and its `prefix F` |

Uninstall the old Claude plugin (`claude plugin uninstall porter@porter`) before installing the new one.

## Behaviour worth knowing

- An nvim you opened yourself is never closed; ytta adopts it as the window's editor.
- Coach mode blocks `Edit`, `Write`, `MultiEdit` and `NotebookEdit` in Claude Code. It does not block file writes made through `Bash`; the prompt asks Claude not to. Other agents have no such hook yet.

## Options

```lua
require("ytta_porter").setup({
  agents = {
    claude = { cmd = "claude", prompt_arg = true },
    codex = { cmd = "codex", prompt_arg = true },
    gemini = { cmd = "gemini" },
    agy = { cmd = "agy" },
    opencode = { cmd = "opencode" },
  },
  agent = nil, -- nil asks once and remembers
  agent_size = "40%",
  autoreload = true,
  follow = "open",
  ytta_cmd = nil,
  ask_prefix = "Explain only, do not edit files.",
  -- coach_prefix, coach_levels, check_prompt, presets: see lua/ytta_porter/config.lua
})
```

## Development

```sh
make test       # lua specs, bach unit tests for bin/ytta-porter, then the tmux integration suite (-L ytta-porter-test)
make lint       # shellcheck
make validate   # claude plugin validate
```

`tests/ytta-porter.test.sh` uses [bach](https://bach.sh), vendored at `tests/vendor/bach.sh` (v0.7.2, MPL-2.0 or GPL-3.0), and needs bash 4.3 or newer. Every external command there is a dry run. The integration suite never talks to your running tmux server, builds fake agents with `cc`, and stands in a fake `ytta` for the agent list, `ytta send` and session events.

Pull requests are squash merged and their title becomes the changelog line, so it follows Conventional Commits. Releases are cut by release-please.
