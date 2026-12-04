# Contributing

Issues and pull requests are welcome. For anything larger than a fix, open an
issue first so we can agree on the shape.

## Ground rules

- **ytta owns the agents.** Finding agents, typing into them and opening their
  edits go through ytta (`ytta list`, `ytta send`, editor follow). ytta-porter
  adds what only nvim can do. Without ytta it falls back to Claude panes and a
  plain paste, and nothing more.
- **Never interrupt the user.** An edit never moves the cursor while you type
  or while another buffer has unsaved changes, and `on_edit` returns at once so
  ytta never waits on the UI.
- **Nothing private is kept.** Prompts and edited paths are passed on, never
  written to disk. The only saved state is the name of the agent to start.
- **Every change comes with a test.** A bug fix comes with a test that fails
  without it.
- **Tests never touch your tmux.** The integration suite runs on its own
  `tmux -L ytta-porter-test` server with fake agents and a fake `ytta`; keep it
  that way.
- **Comments only for a non-obvious why**, one line. Public functions keep
  their one-line `---` doc.

## Build and test

```sh
make test       # lua specs, bach unit tests, the tmux integration suite
make lint       # shellcheck, stylua --check, luacheck
make fmt        # stylua
make validate   # claude plugin validate
```

You need tmux, nvim 0.11+, jq, a C compiler (for the fake agents), and bash
4.3+ for the bach tests. CI runs the suite on Linux and macOS, on nvim stable
and 0.11.

## Adding an agent to start

Add it to `agents` in `lua/ytta_porter/config.lua`. Set `prompt_arg = true`
only when you checked that the agent takes its first prompt as an argument;
otherwise the prompt goes through `ytta send` once ytta sees the session
begin, which needs ytta's hooks for that agent. Tracking a new agent at all is
ytta's job.

## Keep the docs in step

| Changed | Also update |
|---|---|
| a command, an option, a key | `doc/guide.md` and `doc/ytta-porter.txt` |
| how to install or try it | `README.md`, which stays at what someone needs to try ytta-porter |
| what the Claude hook does | `SECURITY.md` |

## Commits and releases

Pull requests are squash merged, so the PR title becomes the commit on `main`
and the changelog line. Use Conventional Commits: `feat`, `fix` and `perf`
cut a release through release-please; `docs`, `test`, `ci`, `refactor` and
`chore` do not. A breaking change uses `feat!` with a `BREAKING CHANGE:`
footer that says what users must change.

Security reports go through [SECURITY.md](SECURITY.md), never a public issue.
