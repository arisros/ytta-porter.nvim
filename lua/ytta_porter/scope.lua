local M = {}

local function is_function(node_type)
  if node_type:find("call") or node_type:find("type") then
    return false
  end
  return node_type:find("function") ~= nil or node_type:find("method") ~= nil or node_type == "func_literal"
end

---@param buf integer
---@param row integer 0-based
---@return integer?, integer? 1-based start and end line of the enclosing function
function M.enclosing_function(buf, row)
  local line = vim.api.nvim_buf_get_lines(buf, row, row + 1, false)[1] or ""
  local col = #line:match("^%s*")
  local ok, node = pcall(vim.treesitter.get_node, { bufnr = buf, pos = { row, col } })
  if not ok then
    return nil
  end
  while node do
    if is_function(node:type()) then
      local sr, _, er, ec = node:range()
      if ec == 0 and er > sr then
        er = er - 1
      end
      return sr + 1, er + 1
    end
    node = node:parent()
  end
end

---@class ytta_porter.Scope
---@field buf integer
---@field file string absolute path
---@field s integer 1-based
---@field e integer 1-based

--- Selection or command range first, then the enclosing function, then the cursor line.
---@param range? {line1:integer, line2:integer}
---@return ytta_porter.Scope?
function M.get(range)
  local buf = vim.api.nvim_get_current_buf()
  local file = vim.api.nvim_buf_get_name(buf)
  if file == "" or vim.bo[buf].buftype ~= "" then
    return nil
  end
  file = vim.fn.fnamemodify(file, ":p")
  local s, e
  local mode = vim.fn.mode()
  if mode:match("^[vV\22]") then
    s, e = vim.fn.line("v"), vim.fn.line(".")
    vim.api.nvim_feedkeys(vim.keycode("<Esc>"), "nx", false)
  elseif range then
    s, e = range.line1, range.line2
  else
    local row = vim.api.nvim_win_get_cursor(0)[1]
    s, e = M.enclosing_function(buf, row - 1)
    s, e = s or row, e or row
  end
  if s > e then
    s, e = e, s
  end
  return { buf = buf, file = file, s = s, e = e }
end

---@param scope ytta_porter.Scope
function M.diagnostics(scope)
  local out = {}
  for _, d in ipairs(vim.diagnostic.get(scope.buf)) do
    local l = d.lnum + 1
    if l >= scope.s and l <= scope.e then
      out[#out + 1] = ("L%d: %s"):format(l, d.message:gsub("\n", " "))
    end
  end
  return out
end

return M
