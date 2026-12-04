# ytta-porter guide

Everything the [README](../README.md) leaves out.

```mermaid
flowchart TB
  N["nvim + ytta-porter (left)"] -->|"ask / do / suggest: ytta send @file#L10-30 + prompt"| A["agent (right)"]
  A -->|"hook"| Y["ytta"]
  Y -->|"editor follow: ytta_porter.on_edit"| N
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

With ytta's editor follow on (`prefix F` in an agent's pane), each edit reaches ytta-porter as `on_edit`:

- the agent you focused last moves the cursor to the changed line, never while you type or while another buffer has unsaved changes (`follow = "notify"` never moves it)
- the winbar names the file and the agent, `calc.go:30  ▲ agy`, and turns red when an agent changed a file you have unsaved edits in
- every edit goes to the `ytta edits` quickfix list with the agent, session and branch; `:YttaPorter edits agy` shows one agent's

An nvim you opened yourself is never closed; ytta adopts it as the window's editor.

## Coach mode

Claude suggests, you type. It needs the Claude Code plugin, which only installs the hook that blocks Claude's edits while coach mode is on:

```sh
claude plugin marketplace add arisros/ytta-porter.nvim
claude plugin install ytta-porter@ytta-porter
```

It blocks `Edit`, `Write`, `MultiEdit` and `NotebookEdit`. It does not block file writes made through `Bash`; the prompt asks Claude not to. Other agents have no such hook yet.

## tmux keys

Optional, with tpm: `set -g @plugin 'arisros/ytta-porter.nvim'`.

| Key | Option | Does |
|---|---|---|
| `prefix N` | `@ytta-porter-key-open` | From an agent: open or focus its editor. From the editor: jump to the agent. |
| `prefix G` | `@ytta-porter-key-coach` | Toggle coach mode |

Set an option to `""` to leave that key unbound. `@ytta-porter-editor-size` (default `50%`) sizes the editor pane. Following edits is ytta's `prefix F`.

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

`:checkhealth ytta_porter` shows what it found: tmux, ytta, the agents it can start, the coach mode plugin.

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

## Development

```sh
make test       # lua specs, bach unit tests for bin/ytta-porter, then the tmux integration suite (-L ytta-porter-test)
make lint       # shellcheck, stylua --check and luacheck
make fmt        # stylua
make validate   # claude plugin validate
```

`tests/ytta-porter.test.sh` uses [bach](https://bach.sh), vendored at `tests/vendor/bach.sh` (v0.7.2, MPL-2.0 or GPL-3.0), and needs bash 4.3 or newer. Every external command there is a dry run. The integration suite never talks to your running tmux server, builds fake agents with `cc`, and stands in a fake `ytta` for the agent list, `ytta send` and session events.

Pull requests are squash merged and their title becomes the changelog line, so it follows Conventional Commits. Releases are cut by release-please.
