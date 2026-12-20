-- [[ GLOBALS BEGIN ]]
-- Loaded by init.lua before any plugin/ file is sourced.
vim.g.mapleader = " "
vim.g.maplocalleader = ","

-- Fix markdown indentation settings
vim.g.markdown_recommended_style = 0

-- Python things for neovim's usage
--[[
NOTE: to get this to work properly, it is expecting that you do the following:
    - Install `pyenv` (and the `virtualenv` subcommand if it isn't there already)
    - Run `pyenv virtualenv 3.9.10 neovim3` (can be the latest stable version, try to keep a version behind)
    - Run `pyenv activate neovim3 && pip install neovim`
    - To get the string below, run `pyenv which python`
]]
vim.g.python3_host_prog = vim.fn.expand("~/.pyenv/versions/neovim3/bin/python")

-- [[ GLOBALS END ]]
--
-- [[ OPTIONS BEGIN ]]
-- Use ':help' for more information on any of these

local o = vim.o

o.autoread = true -- If a file is changed, re-read it to update the view
o.autowrite = true -- Enable auto write
o.breakindent = true -- Softwrapped lines keep the indent of the line they wrap
o.breakindentopt = "list:-1" -- Hang wrapped list items under the text, not the marker (uses 'formatlistpat')
-- only set clipboard if not in ssh, to make sure the OSC 52
-- integration works automatically.
o.clipboard = vim.env.SSH_TTY and "" or "unnamedplus" -- Sync with system clipboard
-- Inside Rex, OSC 52 copies land on the clipboard of whichever Rex app drives
-- the pane, even one on another machine. Rex answers OSC 52 reads with nothing,
-- so pbcopy keeps this Mac's clipboard current for pastes through pbpaste.
if vim.env.REX_BLOCK and not vim.env.SSH_TTY then
  local osc52 = require("vim.ui.clipboard.osc52")
  local function copy(reg)
    local send = osc52.copy(reg)
    return function(lines)
      send(lines)
      vim.system({ "pbcopy" }, { stdin = table.concat(lines, "\n") }):wait()
    end
  end
  vim.g.clipboard = {
    name = "rex",
    copy = { ["+"] = copy("+"), ["*"] = copy("*") },
    paste = { ["+"] = { "pbpaste" }, ["*"] = { "pbpaste" } },
  }
end
o.completeopt = "menu,menuone,noselect"
o.conceallevel = 0 -- Show all markup characters (backticks, emphasis markers, link brackets)
o.confirm = true -- Confirm to save changes before exiting modified buffer
o.cursorline = true -- Enable highlighting of the current line
o.expandtab = true -- Use spaces instead of tabs
o.fillchars = table.concat({
  "diff:╱",
  "eob: ",
  "fold: ",
  "foldclose:\239\145\160", -- U+F460
  -- Lines merely nested inside open folds get nothing; without this the fold
  -- column falls back to printing the numeric fold level next to the line number.
  "foldinner: ",
  "foldopen:\239\145\188", -- U+F47C
  "foldsep: ",
}, ",")
o.foldcolumn = "1" -- Fixed rather than "auto:1": the column doubles as the number's left pad, so it must not collapse in a buffer with no folds
o.foldlevel = 99
o.foldmethod = "indent"
o.foldtext = "v:lua.require'config.folds'.foldtext()"
o.formatoptions = "jcroqlnt" -- tcqj
o.grepformat = "%f:%l:%c:%m"
o.grepprg = "rg --vimgrep"
o.hidden = true -- Abandoned buffers are hidden instead
o.ignorecase = true -- Ignore case
o.inccommand = "nosplit" -- Preview :s in the buffer; plugins.substitute-preview lists every line it changes
o.jumpoptions = "view"
o.laststatus = 3 -- global statusline
o.showtabline = 1 -- Tabline only with two or more tabs
o.linebreak = true -- Wrap lines at convenient points
o.list = true -- Show some invisible characters (tabs...
o.mouse = "a" -- Enable mouse mode
o.mousemoveevent = true -- Feeds the <C-MouseMove> link highlight in config/keymaps.lua
o.mousescroll = "ver:3,hor:1" -- Shift-scroll one column at a time (default hor:6 overshoots)
o.number = true -- Print line number
o.numberwidth = 4 -- One digit's worth; plugin/mini/statuscolumn.lua resizes it per window to fit the buffer
o.pumblend = 10 -- Popup blend
o.pumheight = 10 -- Maximum number of entries in a popup
o.relativenumber = true -- Relative line numbers
o.scrolloff = 10 -- Lines of context
o.sessionoptions = table.concat({
  "blank",
  "buffers",
  "curdir",
  "tabpages",
  "winsize",
  "winpos",
  "help",
  "globals",
  "skiprtp",
  "folds",
  "terminal",
}, ",")
o.shiftround = true -- Round indent
o.shiftwidth = 2 -- Size of an indent
vim.opt.shortmess:append("sWaIcC") -- Avoid a bunch of "hit Enter" prompts
o.showcmd = true -- Show the command in the last line of the string
o.showmode = false -- Dont show mode since we have a statusline
o.sidescrolloff = 8 -- Columns of context
o.signcolumn = "yes" -- Always show the signcolumn, otherwise it would shift the text each time
o.smartcase = true -- Don't ignore case with capitals
o.smartindent = true -- Insert indents automatically
o.smoothscroll = true
o.spelllang = "en"
o.splitbelow = true -- Put new windows below current
o.splitkeep = "screen"
o.splitright = true -- Put new windows right of current
o.swapfile = false -- Disable the swapfile
o.tabstop = 2 -- Number of spaces tabs count for
o.termguicolors = true -- True color support
o.timeoutlen = vim.g.vscode and 1000 or 300 -- Lower than default (1000) to quickly trigger which-key
o.undofile = true
o.undolevels = 10000
o.updatetime = 200 -- Save swap file and trigger CursorHold
o.virtualedit = "block" -- Allow cursor to move where there is no text in visual block mode
o.wildmenu = true -- Command line completion stuff
o.wildmode = "longest:full,full" -- Command-line completion mode
o.winborder = "rounded" -- Default border for every float, mini.* windows included
o.winminwidth = 5 -- Minimum window width
o.wrap = false -- Disable line wrap

-- [[ OPTIONS END ]]
