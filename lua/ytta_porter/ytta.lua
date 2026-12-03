local config = require("ytta_porter.config")

local M = {}

--- The ytta binary: the configured one, else the one ytta's tmux-init recorded, else ytta on PATH.
---@return string?
function M.bin()
  local cmd = config.options.ytta_cmd
  if cmd and cmd ~= "" then
    return cmd
  end
  local res = vim.system({ "tmux", "show", "-gqv", "@ytta_bin" }, { text = true }):wait()
  local recorded = vim.trim(res.stdout or "")
  if recorded ~= "" and vim.fn.executable(recorded) == 1 then
    return recorded
  end
  if vim.fn.executable("ytta") == 1 then
    return "ytta"
  end
end

--- Every live agent ytta tracks, or nil when ytta is not installed.
---@return table[]?
function M.agents()
  local bin = M.bin()
  if not bin then
    return nil
  end
  local res = vim.system({ bin, "list", "--json" }, { text = true }):wait()
  if res.code ~= 0 then
    return nil
  end
  local ok, list = pcall(vim.json.decode, res.stdout or "")
  return ok and type(list) == "table" and list or nil
end

--- Type text into the agent in pane and submit it; ytta checks the agent is still there.
---@return boolean
function M.send(pane, text)
  local bin = M.bin()
  if not bin then
    return false
  end
  return vim.system({ bin, "send", pane }, { text = true, stdin = text }):wait().code == 0
end

--- Call cb once ytta hears a session begin in pane, or with false after timeout_ms; asleep in tmux meanwhile.
---@param cb fun(ok: boolean)
function M.on_begin(pane, timeout_ms, cb)
  local bin = M.bin()
  if not bin then
    return cb(false)
  end
  local done = false
  local proc
  local function finish(ok)
    if done then
      return
    end
    done = true
    pcall(function()
      proc:kill(15)
    end)
    vim.schedule(function()
      cb(ok)
    end)
  end
  proc = vim.system({ bin, "events", "--follow", "--json", "-n", "0", "--pane", pane }, {
    text = true,
    stdout = function(_, data)
      for line in (data or ""):gmatch("[^\n]+") do
        local ok, ev = pcall(vim.json.decode, line)
        if ok and type(ev) == "table" and ev.event == "Begin" then
          finish(true)
        end
      end
    end,
  })
  vim.defer_fn(function()
    finish(false)
  end, timeout_ms)
end

return M
