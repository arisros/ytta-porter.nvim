local agent = require("ytta_porter.agent")
local config = require("ytta_porter.config")
local scope = require("ytta_porter.scope")
local tmux = require("ytta_porter.tmux")

local M = {}

local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h:h")
M.bin = root .. "/bin/ytta-porter"

local function notify(msg, level)
  vim.notify(msg, level or vim.log.levels.INFO, { title = "ytta-porter" })
end

local function in_tmux()
  if tmux.me() then
    return true
  end
  notify("ytta-porter needs nvim running inside tmux", vim.log.levels.WARN)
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
  local paired = tmux.opt(me, "@ytta_porter_agent")
  return paired ~= "" and tmux.opt(paired, "@ytta_porter_coach") == "on"
end

--- Send `body` about the scope to the paired agent, starting the chosen agent if there is none.
local function dispatch(sc, body)
  tmux.find(function(pane)
    if pane then
      tmux.send(pane, M.mention(sc, tmux.agent_cwd(pane)) .. " " .. body)
      return
    end
    tmux.spawn(M.mention(sc, vim.fn.getcwd()) .. " " .. body, function(_, err)
      if err then
        notify(err, vim.log.levels.ERROR)
      end
    end)
  end)
end

local function with_scope(range, fn)
  if not in_tmux() then
    return
  end
  local sc = scope.get(range)
  if not sc then
    notify("ytta-porter works on file buffers", vim.log.levels.WARN)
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
    input("Ask the agent: ", question, function(q)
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
    pick(presets, "Agent, do", name, function(item)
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
    notify(vim.trim(res.stderr or "ytta-porter failed"), vim.log.levels.ERROR)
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

--- Pick the agent ytta-porter starts when the window has none, or set it by name.
function M.choose_agent(name)
  if name and name ~= "" then
    if not config.options.agents[name] then
      notify(("unknown agent %q"):format(name), vim.log.levels.WARN)
      return
    end
    agent.save(name)
    notify(name .. " starts when a window has no agent")
    return
  end
  agent.choose(function(picked)
    if picked then
      notify(picked .. " starts when a window has no agent")
    end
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
      notify("no agent pane in this window", vim.log.levels.WARN)
    end
  end)
end

local subcommands = {
  ask = function(a, r)
    M.ask(a, r)
  end,
  ["do"] = function(a, r)
    M.act(a, r)
  end,
  suggest = function(a, r)
    M.suggest(a, r)
  end,
  check = function(_, r)
    M.check(r)
  end,
  coach = function(a)
    M.coach(a ~= "" and a or nil)
  end,
  focus = function()
    M.focus()
  end,
  edits = function(a)
    M.show_edits(a)
  end,
  agent = function(a)
    M.choose_agent(a)
  end,
}

local function complete(arglead, line)
  local words = vim.split(line, "%s+")
  local list
  if #words <= 2 then
    list = vim.tbl_keys(subcommands)
  elseif words[2] == "do" then
    list = vim.tbl_map(function(p)
      return p.name
    end, config.options.presets)
    list[#list + 1] = "custom"
  elseif words[2] == "suggest" then
    list = vim.tbl_map(function(p)
      return p.name
    end, config.options.coach_levels)
  elseif words[2] == "coach" then
    list = { "on", "off" }
  elseif words[2] == "edits" then
    list = M.edit_agents()
  elseif words[2] == "agent" then
    list = vim.tbl_keys(config.options.agents)
  else
    return {}
  end
  table.sort(list)
  return vim.tbl_filter(function(w)
    return vim.startswith(w, arglead)
  end, list)
end

--- Every edit ytta reported to this nvim, oldest first: file, line, agent (short), label (agent, session, branch), time.
M.edits = {}

local function add_to_quickfix(item)
  local id = vim.g.ytta_qf_id
  if id and vim.fn.getqflist({ id = id }).id == id then
    vim.fn.setqflist({}, "a", { id = id, items = { item } })
  else
    vim.fn.setqflist({}, " ", { title = "ytta edits", items = { item } })
    vim.g.ytta_qf_id = vim.fn.getqflist({ id = 0 }).id
  end
end

local function winbar(text, hl)
  vim.api.nvim_set_hl(0, "YttaFollow", { default = true, link = "WinBar" })
  vim.api.nvim_set_hl(0, "YttaConflict", { default = true, ctermfg = 15, ctermbg = 1, fg = "#ffffff", bg = "#cc3333", bold = true })
  local win = vim.api.nvim_get_current_win()
  text = vim.fn.strcharpart(text, 0, vim.api.nvim_win_get_width(win) - 1)
  vim.wo[win].winbar = "%#" .. hl .. "#" .. (text:gsub("%%", "%%%%"))
end

--- Called by ytta over RPC for each edit an agent makes. Returns at once so ytta never waits on the UI.
---@param ev {file: string, line: integer, agent: string, label: string, move: boolean}
function M.on_edit(ev)
  vim.schedule(function()
    M.edits[#M.edits + 1] = { file = ev.file, line = ev.line, agent = ev.agent, label = ev.label, time = os.time() }
    add_to_quickfix({ filename = ev.file, lnum = ev.line, text = ev.label })
    vim.cmd("silent! checktime")
    local buf = vim.fn.bufnr(ev.file)
    local clash = buf > 0 and vim.bo[buf].modified
    local mode = vim.api.nvim_get_mode()
    local typing = mode.blocking or mode.mode ~= "n"
    local busy = typing or vim.bo.buftype ~= "" or (vim.bo.modified and vim.api.nvim_buf_get_name(0) ~= ev.file)
    local moved = false
    if ev.move and config.options.follow == "open" and not busy then
      local shortmess = vim.o.shortmess
      vim.opt.shortmess:append("A")
      moved = pcall(vim.cmd, ("drop +%d %s"):format(ev.line, vim.fn.fnameescape(ev.file)))
      vim.o.shortmess = shortmess
      if moved then
        vim.cmd("normal! zz")
      end
    end
    local where = vim.fn.fnamemodify(ev.file, ":t") .. ":" .. ev.line
    if clash then
      winbar(" ⚠ " .. where .. " changed by " .. ev.agent .. ", yours unsaved: :e! theirs, :w! yours", "YttaConflict")
      return
    end
    local tail = ""
    if not ev.move then
      tail = " · queued"
    elseif typing then
      tail = " · you are typing"
    elseif not moved then
      tail = " · :YttaPorter edits"
    end
    winbar(" " .. where .. "  " .. ev.agent .. tail, "YttaFollow")
  end)
  return 0
end

--- Open the edits ytta reported in the quickfix window, only those whose agent matches `filter` when given.
function M.show_edits(filter)
  local items = {}
  for _, e in ipairs(M.edits) do
    if not filter or filter == "" or e.agent:find(filter, 1, true) or e.label:find(filter, 1, true) then
      items[#items + 1] = { filename = e.file, lnum = e.line, text = e.label }
    end
  end
  if #items == 0 then
    notify(filter and filter ~= "" and ("no edits by %s"):format(filter) or "no agent edits yet")
    return
  end
  local title = "ytta edits" .. ((filter and filter ~= "") and (": " .. filter) or "")
  vim.fn.setqflist({}, " ", { title = title, items = items })
  vim.cmd("copen")
end

--- The agents that made the reported edits, by name without their icon.
function M.edit_agents()
  local seen, list = {}, {}
  for _, e in ipairs(M.edits) do
    local name = e.agent:gsub("^%S+%s+", "")
    if not seen[name] then
      seen[name] = true
      list[#list + 1] = name
    end
  end
  return list
end

local function announce()
  local me = tmux.me()
  if not me or vim.v.servername == "" then
    return
  end
  vim.system({ "tmux", "set", "-p", "-t", me, "@ytta_porter_nvim", vim.v.servername })
  vim.api.nvim_create_autocmd("VimLeavePre", {
    group = vim.api.nvim_create_augroup("ytta_porter_announce", { clear = true }),
    callback = function()
      vim.system({ "tmux", "set", "-pu", "-t", me, "@ytta_porter_nvim" }):wait(500)
    end,
  })
end

function M.setup(opts)
  config.setup(opts)
  announce()

  vim.api.nvim_create_user_command("YttaPorter", function(cmd)
    local sub, rest = cmd.args:match("^(%S+)%s*(.*)$")
    local fn = subcommands[sub or ""]
    if not fn then
      notify("usage: YttaPorter ask|do|suggest|check|coach|focus|edits|agent", vim.log.levels.WARN)
      return
    end
    local range = cmd.range > 0 and { line1 = cmd.line1, line2 = cmd.line2 } or nil
    fn(rest, range)
  end, {
    nargs = "+",
    range = true,
    complete = complete,
    desc = "Ask or instruct an agent about the code under the cursor, or review its edits",
  })

  if config.options.autoreload then
    vim.o.autoread = true
    vim.api.nvim_create_autocmd({ "FocusGained", "BufEnter", "CursorHold" }, {
      group = vim.api.nvim_create_augroup("ytta_porter_autoreload", { clear = true }),
      callback = function()
        if vim.fn.getcmdwintype() == "" and vim.fn.mode() ~= "c" then
          vim.cmd("silent! checktime")
        end
      end,
    })
  end
end

return M
