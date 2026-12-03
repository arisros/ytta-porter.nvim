local config = require("ytta_porter.config")

local M = {}

local function saved_path()
  return vim.fn.stdpath("state") .. "/ytta-porter/agent"
end

--- The agent to start: the configured one, else the one picked before, else nil.
---@return string?
function M.current()
  local name = config.options.agent
  if name and config.options.agents[name] then
    return name
  end
  local f = io.open(saved_path(), "r")
  if not f then
    return nil
  end
  name = vim.trim(f:read("*a") or "")
  f:close()
  return config.options.agents[name] and name or nil
end

--- Remember name as the agent to start from now on.
function M.save(name)
  vim.fn.mkdir(vim.fn.fnamemodify(saved_path(), ":h"), "p")
  local f = io.open(saved_path(), "w")
  if f then
    f:write(name .. "\n")
    f:close()
  end
end

--- The configured agents whose command is installed, the current one first.
---@return string[]
function M.installed()
  local current, list = M.current(), {}
  for name, a in pairs(config.options.agents) do
    if vim.fn.executable(vim.split(a.cmd, " ")[1]) == 1 and name ~= current then
      list[#list + 1] = name
    end
  end
  table.sort(list)
  if current then
    table.insert(list, 1, current)
  end
  return list
end

--- Ask which agent to start and remember the answer; cb gets nil when the picker is dismissed.
---@param cb fun(name: string?)
function M.choose(cb)
  local list = M.installed()
  if #list == 0 then
    return cb(nil)
  end
  vim.ui.select(list, { prompt = "Start which agent?" }, function(name)
    if name then
      M.save(name)
    end
    cb(name)
  end)
end

--- The current agent, else ask once.
---@param cb fun(name: string?)
function M.resolve(cb)
  local name = M.current()
  if name then
    return cb(name)
  end
  M.choose(cb)
end

return M
