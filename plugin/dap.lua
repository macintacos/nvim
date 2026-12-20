-- github.com/mfussenegger/nvim-dap + github.com/igorlfs/nvim-dap-view
-- Debug Adapter Protocol client and its panel; Rust debugs through codelldb, which rustaceanvim wires up.
vim.pack.add({
  "https://github.com/mfussenegger/nvim-dap",
  "https://github.com/igorlfs/nvim-dap-view",
}, { load = false })

-- Pin dap-view's panel and console, so :only keeps them beside the code being
-- debugged. dap-view names a buffer's filetype after opening its window, and swaps
-- console buffers into a window already open, so this watches both events.
-- Fires: when a buffer gets its filetype or is shown in a window.
vim.api.nvim_create_autocmd({ "FileType", "BufWinEnter" }, {
  group = vim.api.nvim_create_augroup("pin_dap_view", { clear = true }),
  callback = function(event)
    if vim.list_contains({ "dap-view", "dap-view-term" }, vim.bo[event.buf].filetype) then
      for _, win in ipairs(vim.fn.win_findbuf(event.buf)) do
        vim.wo[win].winpinned = true
      end
    end
  end,
})
