# Security

## Reporting

Report vulnerabilities privately through
[GitHub private vulnerability reporting](https://github.com/arisros/ytta-porter.nvim/security/advisories/new).
Please do not open a public issue. Expect an acknowledgement within a week;
this project has a single maintainer.

## Supported versions

Only the latest release receives fixes.

## Scope

Areas worth a close look:

- **The Claude Code hook.** `bin/ytta-porter guard` runs on every file edit
  Claude makes. It reads the hook's JSON from stdin, discards it, and only
  answers with a deny while coach mode is on for that pane.
- **Text typed into panes.** Prompts go through `ytta send`, which types only
  into a pane whose agent is still running. Without ytta, a bracketed paste
  is sent to the pane the user paired or picked.
- **Starting an agent.** The command comes from the user's `agents` config and
  runs through `tmux split-window`; the first prompt is shell-escaped.
- **Edits reported by ytta.** ytta calls `ytta_porter.on_edit` over the nvim
  socket with a file path, a line and a label, passed as arguments, never
  evaluated as code. Nothing from it is written to disk.
- **The saved agent.** The picked agent's name is kept in nvim's state
  directory and only used when it names a configured agent.
