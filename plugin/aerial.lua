-- github.com/stevearc/aerial.nvim
-- Sidebar outlining the current file's symbols
vim.pack.add({ "https://github.com/stevearc/aerial.nvim" }, { load = false })

vim.api.nvim_create_user_command("AerialToggle", function(info)
  vim.api.nvim_del_user_command("AerialToggle")
  vim.cmd.packadd("aerial.nvim")
  require("aerial").setup({
    -- The language server first, so the outline matches the <leader>ji picker.
    backends = { "lsp", "treesitter", "markdown", "asciidoc", "man" },
    filter_kind = require("plugins.mini-pickers.kinds").by_filetype(),
    -- One outline at the editor's right edge, following the focused window.
    attach_mode = "global",
    layout = { default_direction = "right", placement = "edge" },
  })
  vim.cmd.AerialToggle({ args = info.fargs, bang = info.bang })
end, { nargs = "?", bang = true, desc = "Lazy-loaded: aerial.nvim" })
