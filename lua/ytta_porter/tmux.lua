local agent = require("ytta_porter.agent")
local config = require("ytta_porter.config")
local ytta = require("ytta_porter.ytta")

local M = {}

---@return string stdout, integer code
function M.run(args, stdin)
  local res = vim.system(vim.list_extend({ "tmux" }, args), { text = true, stdin = stdin }):wait()
  return vim.trim(res.stdout or ""), res.code
end

function M.opt(pane, name)
  return (M.run({ "show", "-pqv", "-t", pane, name }))
end

function M.set(pane, name, value)
  M.run({ "set", "-p", "-t", pane, name, value })
end

function M.me()
  return vim.env.TMUX_PANE
end

local function pane_info(pane)
  local out, code = M.run({ "display", "-p", "-t", pane, "#{pane_id}\t#{pane_current_command}\t#{pane_current_path}" })
  if code ~= 0 or out == "" then
    return nil
  end
  local id, cmd, path = out:match("^(%S+)\t([^\t]*)\t(.*)$")
  return id and { id = id, cmd = cmd, path = path } or nil
end

--- Claude Code renames its process to its version number, e.g. "2.1.331".
function M.is_claude_cmd(cmd)
  return cmd:match("^claude") ~= nil or cmd:match("^%d+%.%d+%.%d+$") ~= nil
end

function M.agent_cwd(pane)
  local info = pane_info(pane)
  return info and info.path or vim.fn.getcwd()
end

--- Agent panes in this window, except our own: every agent ytta tracks, else Claude found by its process name.
function M.window_agents()
  local me = M.me()
  local out = M.run({ "list-panes", "-t", me, "-F", "#{pane_id}\t#{pane_current_command}\t#{pane_title}" })
  local here, claudes = {}, {}
  for line in out:gmatch("[^\n]+") do
    local id, cmd, title = line:match("^(%S+)\t([^\t]*)\t(.*)$")
    if id and id ~= me then
      here[id] = true
      if M.is_claude_cmd(cmd) then
        claudes[#claudes + 1] = { id = id, title = title, agent = "claude" }
      end
    end
  end
  local agents = ytta.agents()
  if not agents then
    return claudes
  end
  local found = {}
  for _, a in ipairs(agents) do
    if here[a.pane] then
      found[#found + 1] = { id = a.pane, title = a.name, agent = a.agent, state = a.state }
    end
  end
  return found
end

local function listed(list, pane)
  for _, item in ipairs(list) do
    if item.id == pane then
      return true
    end
  end
  return false
end

function M.pair(pane)
  local me = M.me()
  local editor = M.opt(pane, "@ytta_porter_editor")
  local editor_alive = editor ~= "" and pane_info(editor) ~= nil
  M.set(me, "@ytta_porter_agent", pane)
  if not editor_alive or editor == me then
    M.set(me, "@ytta_porter_socket", vim.v.servername)
    if editor ~= me then
      M.set(pane, "@ytta_porter_editor", me)
      M.set(pane, "@ytta_porter_owned", "0")
    end
  end
end

--- The paired agent, else the only agent in this window, else ask. nil when there is none.
---@param cb fun(pane: string?)
function M.find(cb)
  local me = M.me()
  local list = M.window_agents()
  local paired = M.opt(me, "@ytta_porter_agent")
  if paired ~= "" and listed(list, paired) then
    return cb(paired)
  end
  if #list == 0 then
    return cb(nil)
  end
  if #list == 1 then
    M.pair(list[1].id)
    return cb(list[1].id)
  end
  vim.ui.select(list, {
    prompt = "Send to which agent?",
    format_item = function(item)
      return ("%s %s · %s"):format(item.id, item.agent, item.title)
    end,
  }, function(choice)
    if choice then
      M.pair(choice.id)
    end
    cb(choice and choice.id)
  end)
end

--- Start the chosen agent to the right of this pane with `prompt` as its first message; cb gets its pane, or nil.
---@param cb fun(pane: string?, err: string?)
function M.spawn(prompt, cb)
  agent.resolve(function(name)
    if not name then
      return cb(nil, "no agent chosen; set one with :YttaPorter agent")
    end
    local a = config.options.agents[name]
    local cmd = a.prompt_arg and (a.cmd .. " " .. vim.fn.shellescape(prompt)) or a.cmd
    local out, code = M.run({
      "split-window",
      "-h",
      "-l",
      config.options.agent_size,
      "-t",
      M.me(),
      "-c",
      vim.fn.getcwd(),
      "-P",
      "-F",
      "#{pane_id}",
      cmd,
    })
    if code ~= 0 or out == "" then
      return cb(nil, "could not start " .. name)
    end
    M.pair(out)
    if a.prompt_arg then
      return cb(out)
    end
    ytta.on_begin(out, 30000, function(ok)
      if ok and ytta.send(out, prompt) then
        return cb(out)
      end
      cb(out, name .. " started, but the prompt could not be sent: it needs ytta's hooks for " .. name)
    end)
  end)
end

--- Through ytta when it is installed, which submits the way each agent expects; else one bracketed paste and Enter.
function M.send(pane, text)
  if ytta.send(pane, text) then
    return
  end
  M.run({ "load-buffer", "-b", "ytta-porter", "-" }, text)
  M.run({ "paste-buffer", "-p", "-d", "-b", "ytta-porter", "-t", pane })
  vim.defer_fn(function()
    M.run({ "send-keys", "-t", pane, "Enter" })
  end, 80)
end

return M
