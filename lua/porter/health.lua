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
  local res = vim.system({ "claude", "plugin", "list" }, { text = true }):wait()
  if res.code == 0 and (res.stdout or ""):find("porter") then
    h.ok("Claude Code plugin 'porter' installed (hooks active)")
  else
    h.warn("Claude Code plugin 'porter' not found: edits will not open in nvim and coach mode cannot block edits", {
      "claude plugin marketplace add <path or repo of porter.nvim>",
      "claude plugin install porter@porter",
    })
  end
end

return M
