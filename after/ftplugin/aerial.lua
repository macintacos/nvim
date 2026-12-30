-- Both mark code around the cursor; here they would mark names and tree lines.
vim.b.minicursorword_disable = true
vim.b.miniindentscope_disable = true

-- The pickers' selection band on the selected row and, through CursorLineNr, on its
-- margin. A highlight namespace, because modes.nvim resets CursorLine in 'winhighlight'
-- on every window change.
local ns = vim.api.nvim_create_namespace("outline_selection")
vim.api.nvim_set_hl(ns, "CursorLine", { link = "QuickFixLine" })
vim.api.nvim_set_hl(ns, "CursorLineNr", { link = "QuickFixLine" })
for _, win in ipairs(vim.fn.win_findbuf(vim.api.nvim_get_current_buf())) do
  vim.api.nvim_win_set_hl_ns(win, ns)
end
