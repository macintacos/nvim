-- Both mark code around the cursor; here they would mark names and tree lines.
vim.b.minicursorword_disable = true
vim.b.miniindentscope_disable = true

-- The band on the selected row and, through CursorLineNr, on its margin. A highlight
-- namespace, because modes.nvim resets CursorLine in 'winhighlight' on every window change.
local ns = vim.api.nvim_create_namespace("outline_selection")
vim.api.nvim_set_hl(ns, "CursorLine", { link = "OutlineSelected" })
vim.api.nvim_set_hl(ns, "CursorLineNr", { link = "OutlineSelected" })
for _, win in ipairs(vim.fn.win_findbuf(vim.api.nvim_get_current_buf())) do
  vim.api.nvim_win_set_hl_ns(win, ns)
end

-- Shows the selected symbol in the code as the outline's cursor moves, so browsing the
-- outline browses the file. Fires on each cursor move in this outline, and on entering
-- it. The filetype is set again each time the outline shows this buffer, hence the clear.
local group = vim.api.nvim_create_augroup("outline_reveal", { clear = false })
vim.api.nvim_clear_autocmds({ group = group, buf = 0 })
vim.api.nvim_create_autocmd("CursorMoved", {
  group = group,
  buf = 0,
  callback = function()
    require("helpers.outline").reveal()
  end,
})
