-- github.com/mfussenegger/nvim-dap + github.com/igorlfs/nvim-dap-view
-- Debug Adapter Protocol client and its panel; Rust debugs through codelldb, which rustaceanvim wires up.
vim.pack.add({
  "https://github.com/mfussenegger/nvim-dap",
  "https://github.com/igorlfs/nvim-dap-view",
}, { load = false })
