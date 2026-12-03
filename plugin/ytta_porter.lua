if vim.g.loaded_ytta_porter then
  return
end
vim.g.loaded_ytta_porter = true

vim.api.nvim_create_autocmd("VimEnter", {
  once = true,
  callback = function()
    if vim.fn.exists(":YttaPorter") == 0 then
      require("ytta_porter").setup()
    end
  end,
})
