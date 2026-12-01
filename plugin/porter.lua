if vim.g.loaded_porter then
  return
end
vim.g.loaded_porter = true

vim.api.nvim_create_autocmd("VimEnter", {
  once = true,
  callback = function()
    if vim.fn.exists(":Porter") == 0 then
      require("porter").setup()
    end
  end,
})
