local M = {}

function M.check()
  local h = vim.health
  h.start("porter")
  if vim.env.TMUX_PANE then
    h.ok("running inside tmux pane " .. vim.env.TMUX_PANE)
  else
    h.error("not inside tmux: porter only works in a tmux pane")
  end
  for _, exe in ipairs({ "tmux", "jq", require("porter.config").options.claude_cmd }) do
    if vim.fn.executable(exe) == 1 then
      h.ok(exe .. " found")
    else
      h.error(exe .. " not found on PATH")
    end
  end
  local bin = require("porter").bin
  if vim.fn.executable(bin) == 1 then
    h.ok("hook script " .. bin)
  else
    h.error("hook script missing or not executable: " .. bin)
  end
  local ytta = require("porter.ytta").bin()
  if ytta then
    h.ok("ytta " .. ytta .. ": agents of every kind, and their edits open here")
  else
    h.warn("ytta not found: only Claude panes are found, and agents' edits will not open in nvim", {
      "install the ytta tmux plugin (github.com/arisros/ytta) and turn on editor follow with prefix F",
    })
  end
  local res = vim.system({ "claude", "plugin", "list" }, { text = true }):wait()
  if res.code == 0 and (res.stdout or ""):find("porter") then
    h.ok("Claude Code plugin 'porter' installed (coach mode guard active)")
  else
    h.warn("Claude Code plugin 'porter' not found: coach mode cannot block Claude's edits", {
      "claude plugin marketplace add <path or repo of porter.nvim>",
      "claude plugin install porter@porter",
    })
  end
end

return M
