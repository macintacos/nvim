-- Neovim's built-in multicursor (:h multicursor), not a vim.pack plugin
-- multicursor.nvim's keys, driving the built-in cursors through helpers.multicursor

local mc = require("helpers.multicursor")
local map = require("helpers.mappings").map

local function set_cursor_hl()
  vim.api.nvim_set_hl(0, "MCursor", { link = "Cursor" })
end
set_cursor_hl()
-- Draws the extra cursors like the primary, in place of the built-in search
-- color. Fires on every colorscheme load, which resets the group.
vim.api.nvim_create_autocmd("ColorScheme", {
  group = vim.api.nvim_create_augroup("config.multicursor", {}),
  callback = set_cursor_hl,
})

---Wrap `fn(...)` to run once, for the primary. Neovim replays a Lua mapping at
---every cursor (`v:cascading`) when it moves the primary without adding or
---removing a cursor.
---@param fn fun(...)
---@param ... any
---@return fun()
local function primary(fn, ...)
  local args = { ... }
  return function()
    if not vim.v.cascading then
      fn(unpack(args))
    end
  end
end

map("Add Cursor Above", "n", "<C-k>", primary(mc.line, -1))
map("Add Cursor Above", "n", "<C-S-k>", primary(mc.line, -1))
map("Add Cursor Below", "n", "<C-j>", primary(mc.line, 1))
map("Add Cursor Below", "n", "<C-S-j>", primary(mc.line, 1))

map("Add Cursor to Next Match", "n", "<C-n>", primary(mc.match, 1))
map("Add Cursor to Next Match", "n", "gn", primary(mc.match, 1))
map("Add Cursor to Next Match", "n", "gb", primary(mc.match, 1))
map("Add Cursor to Prev Match", "n", "<C-S-n>", primary(mc.match, -1))
map("Add Cursor to Prev Match", "n", "gN", primary(mc.match, -1))
map("Add Cursor to All Matches", "n", "gA", primary(mc.match_all))
map("Add Cursor to All Matches", "n", "gB", primary(mc.match_all))

map("Add Cursor to Next Match", "x", "<C-n>", primary(mc.select_match, 1))
map("Add Cursor to Next Match", "x", "gn", primary(mc.select_match, 1))
map("Add Cursor to Next Match", "x", "gb", primary(mc.select_match, 1))
map("Add Cursor to Prev Match", "x", "<C-S-n>", primary(mc.select_match, -1))
map("Add Cursor to Prev Match", "x", "gN", primary(mc.select_match, -1))
map("Add Cursor to All Matches", "x", "gA", primary(mc.select_all))
map("Add Cursor to All Matches", "x", "gB", primary(mc.select_all))

-- `Q` puts a cursor on each selected line at the cursor's column, so a block
-- first moves the cursor to its left edge for `I`, or its right edge for `A`.
map("Insert at Start of Each Line", "x", "I", function()
  if vim.fn.mode() ~= "\22" then
    return "QI"
  end
  return (vim.fn.virtcol(".") > vim.fn.virtcol("v") and "O" or "") .. "Qi"
end, { expr = true })
map("Append at End of Each Line", "x", "A", function()
  if vim.fn.mode() ~= "\22" then
    return "QA"
  end
  return (vim.fn.virtcol(".") < vim.fn.virtcol("v") and "O" or "") .. "Qa"
end, { expr = true })

-- Rex opens links on cmd-click and passes every ctrl-click through, so this opens
-- URLs and paths itself.
map("Open link under mouse, or toggle cursor", "n", "<C-LeftMouse>", function()
  local hit = require("helpers.links").at_mouse()
  if hit then
    vim.ui.open(hit.target, hit.opts)
    return
  end
  vim.api.nvim_feedkeys(vim.keycode("<C-LeftMouse>"), "nx", false)
  -- The built-in toggle turns 'follow' off, where multicursor.nvim's cursors followed.
  vim.bo[vim.api.nvim_win_get_buf(vim.fn.getmousepos().winid)].follow = true
end)

map("Toggle Cursor", "n", "<C-q>", "Q")
map("Toggle Cursor", "x", "<C-q>", "<Esc>Q")

---Wrap `fn` to run only while the buffer has cursors, else to call `otherwise`.
---@param fn fun()
---@param otherwise? fun()
---@return fun()
local function when_active(fn, otherwise)
  return function()
    if mc.active() then
      fn()
    elseif otherwise then
      otherwise()
    end
  end
end

---A mapping that rotates through the cursors in `dir` while there are any, and
---is `key` otherwise.
---@param key string
---@param dir 1|-1
---@return fun()
local function rotate_or(key, dir)
  return primary(when_active(function()
    mc.rotate(dir)
  end, function()
    vim.api.nvim_feedkeys(vim.v.count1 .. vim.keycode(key), "ni", false)
  end))
end

map("Move to Prev Cursor", "n", "<Left>", rotate_or("<Left>", -1))
map("Move to Next Cursor", "n", "<Right>", rotate_or("<Right>", 1))
-- `c` is free of the other <localleader> groups (mkdnflow's n/i/d/a/p,
-- venv-selector's v).
map("Delete Main Cursor", "n", "<localleader>cd", primary(when_active(mc.delete)))
map("Align Cursors", "n", "<localleader>ca", primary(when_active(mc.align)))
