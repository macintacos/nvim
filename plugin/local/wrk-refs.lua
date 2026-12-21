-- Local plugin (no upstream repo)
-- Typing @@ in a markdown buffer picks a wrk task and puts its ticket, URL, ID, title, or a criterion there.
local map = require("helpers.mappings").map

-- Maps `@` in each markdown buffer, agents' prompt buffers included, so an `@`
-- typed after another opens the wrk task picker (plugins.wrk-refs). Fires when a
-- buffer's filetype becomes markdown.
vim.api.nvim_create_autocmd("FileType", {
  group = vim.api.nvim_create_augroup("WrkRefs", { clear = true }),
  pattern = "markdown",
  callback = function(args)
    map("Pick a wrk task after another @", "i", "@", function()
      return require("plugins.wrk-refs").at()
    end, { buffer = args.buf, expr = true })
  end,
})
