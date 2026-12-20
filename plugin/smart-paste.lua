-- github.com/nemanjamalesija/smart-paste.nvim
-- Context-aware paste indentation: auto-indents pasted text to the surrounding level.
vim.pack.add({ "https://github.com/nemanjamalesija/smart-paste.nvim" }, { load = false })

-- Deferred load (like nvim-surround/ts-comments) so remapping the paste keys
-- doesn't run on the startup critical path. Mirrors the plugin's own VeryLazy
-- recommendation.
vim.schedule(function()
  vim.cmd.packadd("smart-paste.nvim")

  require("smart-paste").setup({ keys = { "p", "P", "]p", "[p" } })
end)
