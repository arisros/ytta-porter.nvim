<h1 align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="doc/img/logo-lockup-dark.svg">
    <img alt="ytta-porter" src="doc/img/logo-lockup-light.svg" width="300">
  </picture>
</h1>

<p align="center">The nvim client for <a href="https://github.com/arisros/ytta">ytta</a>: talk to the coding agents in your tmux window from the code you are reading, and review what they change as they change it.</p>

<p align="center">
  <a href="https://github.com/arisros/ytta-porter.nvim/actions/workflows/ci.yml"><img src="https://github.com/arisros/ytta-porter.nvim/actions/workflows/ci.yml/badge.svg" alt="CI"></a>
  <a href="https://github.com/arisros/ytta-porter.nvim/releases"><img src="https://img.shields.io/github/v/release/arisros/ytta-porter.nvim?sort=semver" alt="Release"></a>
  <img src="https://img.shields.io/badge/nvim-0.11%2B-57a143" alt="nvim 0.11+">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-blue.svg" alt="MIT"></a>
</p>

- **Ask from the code**: send the function under the cursor to any agent in the window (Claude Code, Codex, Gemini CLI, Antigravity, opencode, any agent ytta tracks), or start the one you picked.
- **Review as they edit**: each file an agent edits opens here at the changed line, and every edit lands in a list per agent.
- **Coach mode**: Claude suggests, you type.

## Try it

You need tmux 3.2+, nvim 0.11+ and [ytta](https://github.com/arisros/ytta) 0.10+ with the hooks for your agents.

```lua
-- lazy.nvim
{
  "arisros/ytta-porter.nvim",
  version = "*",
  opts = {},
  keys = {
    { "<leader>aq", "<Cmd>YttaPorter ask<CR>", mode = { "n", "x" }, desc = "Ask the agent about this" },
    { "<leader>ai", "<Cmd>YttaPorter do<CR>", mode = { "n", "x" }, desc = "Have the agent change this" },
    { "<leader>ae", "<Cmd>YttaPorter edits<CR>", desc = "Review the agents' edits" },
    { "<leader>aa", "<Cmd>YttaPorter agent<CR>", desc = "Pick the agent to start" },
  },
}
```

Then:

1. In a tmux window with an agent, put the cursor in a function and press `<leader>aq`: the question goes to that agent.
2. Press `prefix F` in the agent's pane (ytta's editor follow): the files it edits open in this nvim, at the changed line.
3. `<leader>ae` lists every edit, by agent.

With no agent in the window, `<leader>aq` asks once which one to start and remembers it.

## Learn more

The [guide](doc/guide.md) (or `:help ytta-porter` in nvim) has every command, how the agent is picked and started, coach mode, tmux keys, options, upgrading from porter.nvim, and development.

Named after the porters on Rinjani, who carry the load beside you so you can keep your eyes on the trail. The logo is ytta's panes hung from a porter's bamboo pole, its ends the `<` `>` of the code you carry back and forth.

MIT. See [LICENSE](LICENSE).
