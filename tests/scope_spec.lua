-- nvim -l tests/scope_spec.lua
local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h")
package.path = root .. "/lua/?.lua;" .. root .. "/lua/?/init.lua;" .. package.path

local failures = 0
local function eq(name, got, want)
  if vim.deep_equal(got, want) then
    print("ok   " .. name)
  else
    failures = failures + 1
    print(("FAIL %s: got %s, want %s"):format(name, vim.inspect(got), vim.inspect(want)))
  end
end

local scope = require("ytta_porter.scope")

local src = {
  "local M = {}",
  "",
  "function M.retry(n)",
  "  for i = 1, n do",
  "    print(i)",
  "  end",
  "end",
  "",
  "local x = 1",
}
local buf = vim.api.nvim_create_buf(true, false)
vim.api.nvim_buf_set_lines(buf, 0, -1, false, src)
vim.bo[buf].filetype = "lua"
vim.treesitter.start(buf, "lua")
vim.treesitter.get_parser(buf, "lua"):parse()

eq("function body line", { scope.enclosing_function(buf, 4) }, { 3, 7 })
eq("function header line", { scope.enclosing_function(buf, 2) }, { 3, 7 })
eq("outside any function", { scope.enclosing_function(buf, 8) }, {})

local porter = require("ytta_porter")
local sc = { file = "/work/app/internal/retry.go", s = 42, e = 61 }
eq("mention relative to cwd", porter.mention(sc, "/work/app"), "@internal/retry.go#L42-61")
eq("mention outside cwd stays absolute", porter.mention(sc, "/other"), "@/work/app/internal/retry.go#L42-61")

local config = require("ytta_porter.config")
local agent = require("ytta_porter.agent")
config.setup({ agent = "codex" })
eq("configured agent wins", agent.current(), "codex")
config.setup({ agent = "nope" })
eq("an unknown agent is ignored", agent.current(), nil)
agent.save("agy")
eq("the picked agent is remembered", agent.current(), "agy")
config.setup()

local tmux = require("ytta_porter.tmux")
eq("claude by name", tmux.is_claude_cmd("claude"), true)
eq("claude by version", tmux.is_claude_cmd("2.1.331"), true)
eq("shell is not claude", tmux.is_claude_cmd("zsh"), false)

if failures > 0 then
  os.exit(1)
end
