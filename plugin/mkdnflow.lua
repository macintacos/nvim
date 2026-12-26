-- github.com/jakewvincent/mkdnflow.nvim
-- Fluent navigation and management of markdown
vim.pack.add({ "https://github.com/jakewvincent/mkdnflow.nvim" })

-- Reroute mkdnflow's default <leader>-prefixed mappings to <localleader>
-- so they live behind a markdown-flavored prefix instead of crowding the
-- <Space> leader namespace. With g:maplocalleader = "," these resolve to
-- ",X" buffer-local mappings on each FileType=markdown event.
require("mkdnflow").setup({
  foldtext = { object_count_icon_set = "nerdfont" },
  mappings = {
    -- Insert-mode <Tab>/<S-Tab> are mapped in after/ftplugin/markdown.lua instead:
    -- every mkdnflow command for them indents only part of what we want -- MkdnTab
    -- skips a list item that already has text, MkdnIndentListItem drops the cell jump.
    MkdnTab = false,
    MkdnSTab = false,
    MkdnTableNextCell = false,
    MkdnTablePrevCell = false,
    MkdnUpdateNumbering = { "n", "<localleader>nn" },
    MkdnTableNewRowBelow = { "n", "<localleader>ir" },
    MkdnTableNewRowAbove = { "n", "<localleader>iR" },
    MkdnTableNewColAfter = { "n", "<localleader>ic" },
    MkdnTableNewColBefore = { "n", "<localleader>iC" },
    MkdnTableDeleteRow = { "n", "<localleader>dr" },
    MkdnTableDeleteCol = { "n", "<localleader>dc" },
    MkdnTableAlignLeft = { "n", "<localleader>al" },
    MkdnTableAlignRight = { "n", "<localleader>ar" },
    MkdnTableAlignCenter = { "n", "<localleader>ac" },
    MkdnTableAlignDefault = { "n", "<localleader>ax" },
    MkdnFoldSection = { "n", "<localleader>f" },
    MkdnUnfoldSection = { "n", "<localleader>F" },
    MkdnCreateLinkFromClipboard = { { "n", "v" }, "<localleader>p" },
  },
})
