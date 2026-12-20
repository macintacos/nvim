local map = require("helpers.mappings").map
local Cmd = require("helpers.mappings").Cmd
local windows = require("helpers.windows")

-- Unmap 'q'
map("Unmap q", "n", "q", "<nop>")

-- Don't copy things you've pasted over. smart-paste takes these keys over once it
-- loads (plugin/smart-paste.lua) and keeps registers the same way.
map("No-yank paste", "x", "p", "P")

-- make 'Y' yank from current character to end of line
map("Yank to Line End", "n", "Y", "y$")
-- Restores the cursor from Lua: `gv` in a mapping replayed at each multicursor
-- selects the primary's area, merging the cursors into it.
map("Yank and keep cursor", "v", "y", function()
  local pos = vim.api.nvim_win_get_cursor(0)
  -- 'clipboard' makes `+` the default register, and only the implicit one keeps
  -- a yank per multicursor.
  local default = vim.o.clipboard:find("unnamedplus") and "+" or vim.o.clipboard:find("unnamed") and "*" or '"'
  local prefix = vim.v.register == default and "" or '"' .. vim.v.register
  vim.cmd.normal({ prefix .. "y", bang = true })
  vim.api.nvim_win_set_cursor(0, pos)
end)

-- better up/down
map("Down", { "n", "x" }, "j", "v:count == 0 ? 'gj' : 'j'", { expr = true, silent = true })
map("Down", { "n", "x" }, "j", "v:count == 0 ? 'gj' : 'j'", { expr = true, silent = true })
map("Down", { "n", "x" }, "<Down>", "v:count == 0 ? 'gj' : 'j'", { expr = true, silent = true })
map("Down", { "n", "x" }, "<Down>", "v:count == 0 ? 'gj' : 'j'", { expr = true, silent = true })
map("Up", { "n", "x" }, "k", "v:count == 0 ? 'gk' : 'k'", { expr = true, silent = true })
map("Up", { "n", "x" }, "k", "v:count == 0 ? 'gk' : 'k'", { expr = true, silent = true })
map("Up", { "n", "x" }, "<Up>", "v:count == 0 ? 'gk' : 'k'", { expr = true, silent = true })
map("Up", { "n", "x" }, "<Up>", "v:count == 0 ? 'gk' : 'k'", { expr = true, silent = true })

-- Jump to end of line (replaces the default "lowest line in window")
map("End of Line", { "n", "x" }, "L", "$")

-- Resize windows using Alt+WASD
map("Increase Window Height", "n", "<A-w>", Cmd("resize +2"))
map("Decrease Window Height", "n", "<A-s>", Cmd("resize -2"))
map("Decrease Window Width", "n", "<A-a>", Cmd("vertical resize -2"))
map("Increase Window Width", "n", "<A-d>", Cmd("vertical resize +2"))

-- Go to a tab by the number its tabline box shows; past the last tab, stay put.
for nr = 1, 9 do
  map("Go to Tab " .. nr, "n", "<A-" .. nr .. ">", function()
    if nr <= vim.fn.tabpagenr("$") then
      vim.cmd.tabnext(nr)
    end
  end)
end

-- Move Lines (scrolls LSP hover popup first, if one is open).
-- The destination is clamped into the buffer: `:move` aborts with E16 on an
-- address past either end, which is where a move at the top or bottom points.
map("Scroll Hover / Move Down", "n", "J", function()
  if windows.scroll_hover("down") then
    return
  end
  vim.cmd("execute 'move ' . min([line('.') + v:count1, line('$')])")
  vim.cmd("normal! ==")
end)
map("Scroll Hover / Move Up", "n", "K", function()
  if windows.scroll_hover("up") then
    return
  end
  vim.cmd("execute 'move ' . max([line('.') - v:count1 - 1, 0])")
  vim.cmd("normal! ==")
end)
map("Move Down", "v", "J", ":<C-u>execute \"'<,'>move \" . min([line(\"'>\") + v:count1, line('$')])<cr>gv=gv")
map("Move Up", "v", "K", ':<C-u>execute "\'<,\'>move " . max([line("\'<") - v:count1 - 1, 0])<cr>gv=gv')

-- Better indentation
map("Indent left and reselect", "v", "<", "<gv")
map("Indent right and reselect", "v", ">", ">gv")
map("Outdent line", "n", "<", "<<")
map("Indent line", "n", ">", ">>")

-- Clear search and stop snippet on escape. With cursors in normal mode, it turns
-- 'follow' back on or clears them, as multicursor.nvim's <Esc> did.
map("Escape and Clear hlsearch", { "i", "n", "s" }, "<esc>", function()
  vim.cmd("noh")
  if vim.fn.mode() == "n" and require("helpers.multicursor").active() then
    return Cmd("lua require('helpers.multicursor').escape()")
  end
  return "<esc>"
end, { expr = true })

-- Add undo break-points
map("Undo break-point at ,", "i", ",", ",<c-g>u")
map("Undo break-point at .", "i", ".", ".<c-g>u")
map("Undo break-point at ;", "i", ";", ";<c-g>u")

map("Delete Word Backward", { "i", "c" }, "<M-BS>", "<C-w>")

-- Save, no matter what
map("Save File", { "i", "x", "n", "s" }, "<C-s>", "<cmd>w<cr><esc>")

-- Restart in place of the built-in write-and-quit
map("Restart Neovim", "n", "ZZ", Cmd("restart"))

-- Dupe lines up/down
map("Copy line down", "n", "<A-j>", Cmd("t."))
map("Copy line up", "n", "<A-k>", Cmd("t-1"))
map("Copy lines down", "v", "<A-j>", "y`>pgv")
map("Copy line up", "v", "<A-k>", "y`<Pgv")

-- Terminal
map("Terminal", "n", "<C-'>", function()
  Snacks.terminal()
end)
map("Terminal", "t", "<C-'>", function()
  Snacks.terminal()
end)

-- Focus Neotree using CTRL-\
local function neo_tree_focus_toggle()
  local ft = vim.api.nvim_get_option_value("filetype", { buf = 0 })
  if ft == "neo-tree" then
    vim.cmd("Neotree close")
    return
  end

  for _, win in ipairs(vim.api.nvim_list_wins()) do
    local buf = vim.api.nvim_win_get_buf(win)
    local bft = vim.api.nvim_get_option_value("filetype", { buf = buf })
    if bft == "neo-tree" then
      vim.cmd("Neotree focus right")
      return
    end
  end

  vim.cmd("Neotree focus right")
end

map("Toggle neo-tree focus", "n", "<C-\\>", neo_tree_focus_toggle, { silent = true })

-- Join the next/prev line with the current
map("Join Current Line w/ Next", "n", "<A-J>", Cmd("norm! J"))
map("Join Current Line w/ Prev", "n", "<A-K>", Cmd(".-1,.join"))

-- Select parent/child treesitter node (falls back to LSP selection range)
map("Select Parent Node", { "n", "x", "o" }, "<A-o>", function()
  if vim.treesitter.get_parser(nil, nil, { error = false }) then
    require("vim.treesitter._select").select_parent(vim.v.count1)
  else
    vim.lsp.buf.selection_range(vim.v.count1)
  end
end)

map("Select Child Node", { "n", "x", "o" }, "<A-i>", function()
  if vim.treesitter.get_parser(nil, nil, { error = false }) then
    require("vim.treesitter._select").select_child(vim.v.count1)
  else
    vim.lsp.buf.selection_range(-vim.v.count1)
  end
end)

-- Jump and center
map("Jump to Next Empty", "n", "}", "}zz")
map("Jump to Prev Empty", "n", "{", "{zz")

-- Ctrl-hover marks what a ctrl-click would open (plugin/multicursor.lua).
local links = require("helpers.links")
map("Highlight link under mouse", "n", "<C-MouseMove>", links.hover)
map("Clear link highlight", "n", "<MouseMove>", links.unhover)
