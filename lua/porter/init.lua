local config = require("porter.config")
local scope = require("porter.scope")
local tmux = require("porter.tmux")

local M = {}

local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h:h")
M.bin = root .. "/bin/porter"

local function notify(msg, level)
  vim.notify(msg, level or vim.log.levels.INFO, { title = "porter" })
end

local function in_tmux()
  if tmux.me() then
    return true
  end
  notify("porter needs nvim running inside tmux", vim.log.levels.WARN)
  return false
end

function M.mention(sc, cwd)
  local path = sc.file
  if cwd and cwd ~= "" and vim.startswith(path, cwd .. "/") then
    path = path:sub(#cwd + 2)
  end
  return ("@%s#L%d-%d"):format(path, sc.s, sc.e)
end

function M.coach_on()
  local me = tmux.me()
  if not me then
    return false
  end
  local claude = tmux.opt(me, "@porter_claude")
  return claude ~= "" and tmux.opt(claude, "@porter_coach") == "on"
end

--- Send `body` about the scope to the paired Claude, starting one if there is none.
local function dispatch(sc, body)
  tmux.find(function(pane)
    if pane then
      tmux.send(pane, M.mention(sc, tmux.claude_cwd(pane)) .. " " .. body)
      return
    end
    local started = tmux.spawn(M.mention(sc, vim.fn.getcwd()) .. " " .. body)
    if not started then
      notify("could not start Claude", vim.log.levels.ERROR)
    end
  end)
end

local function with_scope(range, fn)
  if not in_tmux() then
    return
  end
  local sc = scope.get(range)
  if not sc then
    notify("porter works on file buffers", vim.log.levels.WARN)
    return
  end
  fn(sc)
end

local function by_name(list, name)
  for _, item in ipairs(list) do
    if item.name == name then
      return item
    end
  end
end

local function pick(list, prompt, name, cb)
  if name and name ~= "" then
    local item = by_name(list, name)
    if not item then
      notify(("unknown choice %q"):format(name), vim.log.levels.WARN)
      return
    end
    return cb(item)
  end
  vim.ui.select(list, {
    prompt = prompt,
    format_item = function(item)
      return item.label
    end,
  }, function(item)
    if item then
      cb(item)
    end
  end)
end

local function input(prompt, given, cb)
  if given and given ~= "" then
    return cb(given)
  end
  vim.ui.input({ prompt = prompt }, function(text)
    if text and text ~= "" then
      cb(text)
    end
  end)
end

function M.ask(question, range)
  with_scope(range, function(sc)
    input("Ask Claude: ", question, function(q)
      dispatch(sc, config.options.ask_prefix .. " " .. q)
    end)
  end)
end

function M.suggest(level, range)
  with_scope(range, function(sc)
    pick(config.options.coach_levels, "Suggestion level", level, function(item)
      input("What do you want to do here? ", nil, function(goal)
        dispatch(sc, ("%s %s Goal: %s"):format(config.options.coach_prefix, item.text, goal))
      end)
    end)
  end)
end

function M.check(range)
  with_scope(range, function(sc)
    dispatch(sc, config.options.check_prompt)
  end)
end

function M.act(name, range)
  with_scope(range, function(sc)
    local presets = vim.list_extend(vim.deepcopy(config.options.presets), {
      { name = "custom", label = "Custom", custom = true },
    })
    pick(presets, "Claude, do", name, function(item)
      local function go(text)
        if item.diagnostics then
          local diags = scope.diagnostics(sc)
          if #diags == 0 then
            notify("no diagnostics in range", vim.log.levels.WARN)
            return
          end
          text = text .. "\n" .. table.concat(diags, "\n")
        end
        if M.coach_on() then
          text = config.options.coach_prefix .. " " .. text
        end
        dispatch(sc, text)
      end
      if item.custom then
        input("Instruction: ", nil, go)
      else
        go(item.text)
      end
    end)
  end)
end

local function bin(args)
  local res = vim.system(vim.list_extend({ M.bin }, args), { text = true }):wait()
  if res.code ~= 0 then
    notify(vim.trim(res.stderr or "porter failed"), vim.log.levels.ERROR)
  end
end

function M.coach(state)
  if not in_tmux() then
    return
  end
  tmux.find(function(pane)
    if not pane then
      notify("no Claude pane to put in coach mode", vim.log.levels.WARN)
      return
    end
    bin({ "coach", pane, state or "toggle" })
  end)
end

function M.focus()
  if not in_tmux() then
    return
  end
  tmux.find(function(pane)
    if pane then
      tmux.run({ "select-pane", "-t", pane })
    else
      notify("no Claude pane in this window", vim.log.levels.WARN)
    end
  end)
end

local subcommands = {
  ask = function(a, r) M.ask(a, r) end,
  ["do"] = function(a, r) M.act(a, r) end,
  suggest = function(a, r) M.suggest(a, r) end,
  check = function(_, r) M.check(r) end,
  coach = function(a) M.coach(a ~= "" and a or nil) end,
  focus = function() M.focus() end,
}

local function complete(arglead, line)
  local words = vim.split(line, "%s+")
  local list
  if #words <= 2 then
    list = vim.tbl_keys(subcommands)
  elseif words[2] == "do" then
    list = vim.tbl_map(function(p) return p.name end, config.options.presets)
    list[#list + 1] = "custom"
  elseif words[2] == "suggest" then
    list = vim.tbl_map(function(p) return p.name end, config.options.coach_levels)
  elseif words[2] == "coach" then
    list = { "on", "off" }
  else
    return {}
  end
  table.sort(list)
  return vim.tbl_filter(function(w) return vim.startswith(w, arglead) end, list)
end

--- Called by `porter follow` over RPC when Claude edits a file. Returns at once so the hook never waits on the UI.
function M.reveal(file, line)
  vim.schedule(function()
    vim.cmd("silent! checktime")
    local mode = vim.api.nvim_get_mode()
    local busy = mode.blocking
      or mode.mode ~= "n"
      or vim.bo.buftype ~= ""
      or (vim.bo.modified and vim.api.nvim_buf_get_name(0) ~= file)
    if config.options.follow ~= "open" or busy then
      notify(("Claude edited %s:%d"):format(vim.fn.fnamemodify(file, ":~:."), line))
      return
    end
    local shortmess = vim.o.shortmess
    vim.opt.shortmess:append("A")
    local ok = pcall(vim.cmd, ("drop +%d %s"):format(line, vim.fn.fnameescape(file)))
    vim.o.shortmess = shortmess
    if ok then
      vim.cmd("normal! zz")
    end
  end)
  return 0
end

local function announce()
  local me = tmux.me()
  if not me or vim.v.servername == "" then
    return
  end
  vim.system({ "tmux", "set", "-p", "-t", me, "@porter_nvim", vim.v.servername })
  vim.api.nvim_create_autocmd("VimLeavePre", {
    group = vim.api.nvim_create_augroup("porter_announce", { clear = true }),
    callback = function()
      vim.system({ "tmux", "set", "-pu", "-t", me, "@porter_nvim" }):wait(500)
    end,
  })
end

function M.setup(opts)
  config.setup(opts)
  announce()

  vim.api.nvim_create_user_command("Porter", function(cmd)
    local sub, rest = cmd.args:match("^(%S+)%s*(.*)$")
    local fn = subcommands[sub or ""]
    if not fn then
      notify("usage: Porter ask|do|suggest|check|coach|focus", vim.log.levels.WARN)
      return
    end
    local range = cmd.range > 0 and { line1 = cmd.line1, line2 = cmd.line2 } or nil
    fn(rest, range)
  end, { nargs = "+", range = true, complete = complete, desc = "Ask or instruct Claude about the code under the cursor" })

  if config.options.autoreload then
    vim.o.autoread = true
    vim.api.nvim_create_autocmd({ "FocusGained", "BufEnter", "CursorHold" }, {
      group = vim.api.nvim_create_augroup("porter_autoreload", { clear = true }),
      callback = function()
        if vim.fn.getcmdwintype() == "" and vim.fn.mode() ~= "c" then
          vim.cmd("silent! checktime")
        end
      end,
    })
  end
end

return M
