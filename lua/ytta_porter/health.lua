local M = {}

function M.check()
  local h = vim.health
  h.start("ytta-porter")
  if vim.env.TMUX_PANE then
    h.ok("running inside tmux pane " .. vim.env.TMUX_PANE)
  else
    h.error("not inside tmux: ytta-porter only works in a tmux pane")
  end
  for _, exe in ipairs({ "tmux", "jq" }) do
    if vim.fn.executable(exe) == 1 then
      h.ok(exe .. " found")
    else
      h.error(exe .. " not found on PATH")
    end
  end
  local agents = require("ytta_porter.agent")
  local installed = agents.installed()
  if #installed > 0 then
    h.ok("agents it can start: " .. table.concat(installed, ", ") .. "; the first one starts when a window has none")
  else
    h.warn("none of the configured agents is installed, so ytta-porter cannot start one")
  end
  local bin = require("ytta_porter").bin
  if vim.fn.executable(bin) == 1 then
    h.ok("hook script " .. bin)
  else
    h.error("hook script missing or not executable: " .. bin)
  end
  local ytta = require("ytta_porter.ytta").bin()
  if ytta then
    h.ok("ytta " .. ytta .. ": agents of every kind, and their edits open here")
  else
    h.warn("ytta not found: only Claude panes are found, and agents' edits will not open in nvim", {
      "install the ytta tmux plugin (github.com/arisros/ytta) and turn on editor follow with prefix F",
    })
  end
  local res = vim.system({ "claude", "plugin", "list" }, { text = true }):wait()
  if res.code == 0 and (res.stdout or ""):find("ytta%-porter") then
    h.ok("Claude Code plugin 'ytta-porter' installed (coach mode guard active)")
  else
    h.info("Claude Code plugin 'ytta-porter' not installed: coach mode cannot block Claude's edits", {
      "claude plugin marketplace add arisros/ytta-porter.nvim",
      "claude plugin install ytta-porter@ytta-porter",
    })
  end
end

return M
