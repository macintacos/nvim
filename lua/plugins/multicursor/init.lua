---Neovim's built-in multicursor, driven the way multicursor.nvim was. Adding a
---cursor leaves one where the primary cursor stands, moves the primary on, and
---turns 'follow' on, so later motions move every cursor and not just the primary.
---
---Cursors are extmarks in the `nvim.multicursor` namespace: setting one adds a
---cursor, deleting one removes it (`:h mcursor-api`).

local M = {}

local ns = vim.api.nvim_create_namespace("nvim.multicursor")
local align_ns = vim.api.nvim_create_namespace("plugins.multicursor.align")

---Whether the current buffer has cursors besides the primary.
---@return boolean
function M.active()
  return #vim.api.nvim_buf_get_extmarks(0, ns, 0, -1, { limit = 1 }) > 0
end

---Leave a cursor where the primary stands.
local function drop()
  local row, col = vim.pos.cursor(0):to_extmark()
  vim.api.nvim_buf_set_extmark(0, ns, row, col, {})
end

---The first line past `lnum` in `dir` long enough to reach display column
---`want`, so a column of cursors skips the lines too short to reach it. At the
---first column every line reaches, blank ones included.
---@param lnum integer
---@param dir 1|-1
---@param want integer
---@return integer?
local function next_line_reaching(lnum, dir, want)
  local last = vim.api.nvim_buf_line_count(0)
  repeat
    lnum = lnum + dir
  until lnum < 1 or lnum > last or want == 1 or vim.fn.virtcol({ lnum, "$" }) > want
  return lnum >= 1 and lnum <= last and lnum or nil
end

---Add a cursor where the primary stands, then move the primary to the next
---line in `dir` that reaches its column, [count] times.
---@param dir 1|-1
function M.line(dir)
  for _ = 1, vim.v.count1 do
    local lnum = vim.fn.line(".")
    local target = next_line_reaching(lnum, dir, vim.fn.virtcol(".", true)[1] --[[@as integer]])
    if not target then
      break
    end
    drop()
    vim.cmd.normal({ math.abs(target - lnum) .. (dir > 0 and "j" or "k"), bang = true })
  end
  vim.bo.follow = true
end

---A case-sensitive pattern for what sits under the cursor: the keyword as a
---whole word, moving the cursor to its start, else the character, else an
---empty line.
---@return string
local function cursor_pattern()
  local char = vim.fn.matchstr(vim.api.nvim_get_current_line(), [[\%]] .. vim.fn.col(".") .. "c.")
  if char == "" then
    return "^$"
  elseif vim.fn.match(char, [[\k]]) == -1 then
    return [[\C\V]] .. vim.fn.escape(char, "\\")
  end
  vim.fn.search([[\<]], "bcW", vim.fn.line("."))
  return [[\C\V\<]] .. vim.fn.escape(vim.fn.expand("<cword>"), "\\") .. [[\>]]
end

---Add a cursor where the primary stands, on the word, character, or empty line
---under it, then move the primary to the next match in `dir`, [count] times.
---@param dir 1|-1
function M.match(dir)
  local pattern = cursor_pattern()
  for _ = 1, vim.v.count1 do
    drop()
    vim.fn.search(pattern, dir > 0 and "" or "b")
  end
  vim.bo.follow = true
end

---Add a cursor at every match of the word, character, or empty line under the
---cursor.
function M.match_all()
  local hits = vim.fn.matchbufline(vim.api.nvim_get_current_buf(), cursor_pattern(), 1, "$") --[[@as { lnum: integer, byteidx: integer }[] ]]
  for _, hit in ipairs(hits) do
    vim.api.nvim_buf_set_extmark(0, ns, hit.lnum - 1, hit.byteidx, {})
  end
  vim.bo.follow = true
end

---A case-sensitive literal pattern for the text of the last Visual selection.
---@return string
local function selection_pattern()
  local lines = vim.fn.getregion(vim.fn.getpos("'<"), vim.fn.getpos("'>"), { type = vim.fn.visualmode() })
  local escaped = vim.tbl_map(function(line)
    return vim.fn.escape(line, "\\")
  end, lines)
  return [[\C\V]] .. table.concat(escaped, [[\n]])
end

---Leave a cursor at the start of the Visual selection, search for its text, and
---select the next match in `dir` with `gn`, which an operator replays at each
---cursor to select that cursor's own match.
---@param dir 1|-1
function M.select_match(dir)
  vim.cmd.normal({ vim.keycode("<Esc>"), bang = true })
  local pattern = selection_pattern()
  vim.fn.setreg("/", pattern)
  vim.api.nvim_win_set_cursor(0, vim.api.nvim_buf_get_mark(0, "<"))
  drop()
  vim.fn.search(pattern, dir > 0 and "" or "b")
  vim.bo.follow = true
  vim.api.nvim_feedkeys("gn", "ni", false)
end

---Put a cursor on every match of the Visual selection's text, each selecting
---its own match.
function M.select_all()
  vim.cmd.normal({ vim.keycode("<Esc>"), bang = true })
  vim.fn.setreg("/", selection_pattern())
  -- `zq` with a search sets each cursor's `gv` to its match.
  vim.cmd.normal({ "zqn", bang = true })
  vim.bo.follow = true
  vim.api.nvim_feedkeys("gv", "ni", false)
end

---Leave a cursor where the primary stands and jump the primary to the next
---cursor in `dir`, so repeating it cycles through every cursor.
---@param dir 1|-1
function M.rotate(dir)
  drop()
  vim.cmd.normal({ dir > 0 and "]C" or "[C", bang = true })
end

---Drop the primary's position from the cursors, moving the primary to the next
---cursor in its place.
function M.delete()
  -- `2Q` removes the cursor the primary landed on, and turns 'follow' off.
  vim.cmd.normal({ "]C2Q", bang = true })
  vim.bo.follow = true
end

---Each row's `n`th cursor, counting the primary, from the left: its byte
---column and the display width of the text before it.
---@param n integer
---@return table<integer, { col: integer, width: integer }>
local function nth_cursors(n)
  local cols = {} ---@type table<integer, integer[]>
  for _, space in ipairs({ ns, align_ns }) do
    for _, mark in ipairs(vim.api.nvim_buf_get_extmarks(0, space, 0, -1, {})) do
      cols[mark[2]] = cols[mark[2]] or {}
      table.insert(cols[mark[2]], mark[3])
    end
  end

  local found = {}
  for row, row_cols in pairs(cols) do
    table.sort(row_cols)
    local col = vim.list.unique(row_cols)[n]
    if col then
      -- A cursor sits on this row, so the line exists.
      local line = vim.api.nvim_buf_get_lines(0, row, row + 1, true)[1] --[[@as string]]
      found[row] = { col = col, width = vim.fn.strdisplaywidth(line:sub(1, col)) }
    end
  end
  return found
end

---Pad every row's cursors with spaces until each row's first cursor shares one
---display column, then each row's second, and so on.
function M.align()
  local primary_row, primary_col = vim.pos.cursor(0):to_extmark()
  local primary = vim.api.nvim_buf_set_extmark(0, align_ns, primary_row, primary_col, {})

  local n = 1
  local cursors = nth_cursors(n)
  while next(cursors) do
    local target = 0
    for _, cursor in pairs(cursors) do
      target = math.max(target, cursor.width)
    end
    for row, cursor in pairs(cursors) do
      if target > cursor.width then
        local pad = (" "):rep(target - cursor.width)
        vim.api.nvim_buf_set_text(0, row, cursor.col, row, cursor.col, { pad })
      end
    end
    n = n + 1
    cursors = nth_cursors(n)
  end

  local primary_pos = vim.api.nvim_buf_get_extmark_by_id(0, align_ns, primary, {})
  vim.api.nvim_buf_clear_namespace(0, align_ns, 0, -1)
  vim.api.nvim_win_set_cursor(0, { primary_pos[1] + 1, primary_pos[2] })
end

---What `<Esc>` does while cursors are active, as in multicursor.nvim: turn
---'follow' back on after a toggle turned it off, else clear the cursors.
function M.escape()
  if vim.bo.follow then
    vim.api.nvim_buf_clear_namespace(0, ns, 0, -1)
  else
    vim.bo.follow = true
  end
end

---Wrap `fn(...)` to run once, for the primary. Neovim replays a Lua mapping at
---every cursor (`v:cascading`) when it moves the primary without adding or
---removing a cursor.
---@param fn fun(...): any
---@param ... any
---@return fun(): any
local function primary(fn, ...)
  local args = { ... }
  return function()
    if not vim.v.cascading then
      return fn(unpack(args))
    end
  end
end

---Wrap `fn` to run only while the buffer has cursors.
---@param fn fun()
---@return fun()
local function when_active(fn)
  return function()
    if M.active() then
      fn()
    end
  end
end

---An `expr` mapping that rotates through the cursors in `dir` while there are
---any, and is `key` otherwise, so a count reaches `key` natively.
---@param key string
---@param dir 1|-1
---@return fun(): string
local function rotate_or(key, dir)
  return function()
    if not M.active() then
      return key
    end
    return vim.v.cascading and "" or ("<Cmd>lua require('plugins.multicursor').rotate(%d)<CR>"):format(dir)
  end
end

local function set_cursor_hl()
  vim.api.nvim_set_hl(0, "MCursor", { link = "Cursor" })
end

---Map multicursor.nvim's keys onto the built-in cursors, and draw the extra
---cursors like the primary.
function M.setup()
  local map = require("helpers.mappings").map

  set_cursor_hl()
  -- Draws the extra cursors like the primary, in place of the built-in search
  -- color. Fires on every colorscheme load, which resets the group.
  vim.api.nvim_create_autocmd("ColorScheme", {
    group = vim.api.nvim_create_augroup("plugins.multicursor", {}),
    callback = set_cursor_hl,
  })

  map("Add Cursor Above", "n", "<C-k>", primary(M.line, -1))
  map("Add Cursor Above", "n", "<C-S-k>", primary(M.line, -1))
  map("Add Cursor Below", "n", "<C-j>", primary(M.line, 1))
  map("Add Cursor Below", "n", "<C-S-j>", primary(M.line, 1))

  map("Add Cursor to Next Match", "n", "<C-n>", primary(M.match, 1))
  map("Add Cursor to Next Match", "n", "gn", primary(M.match, 1))
  map("Add Cursor to Next Match", "n", "gb", primary(M.match, 1))
  map("Add Cursor to Prev Match", "n", "<C-S-n>", primary(M.match, -1))
  map("Add Cursor to Prev Match", "n", "gN", primary(M.match, -1))
  map("Add Cursor to All Matches", "n", "gA", primary(M.match_all))
  map("Add Cursor to All Matches", "n", "gB", primary(M.match_all))

  map("Add Cursor to Next Match", "x", "<C-n>", primary(M.select_match, 1))
  map("Add Cursor to Next Match", "x", "gn", primary(M.select_match, 1))
  map("Add Cursor to Next Match", "x", "gb", primary(M.select_match, 1))
  map("Add Cursor to Prev Match", "x", "<C-S-n>", primary(M.select_match, -1))
  map("Add Cursor to Prev Match", "x", "gN", primary(M.select_match, -1))
  map("Add Cursor to All Matches", "x", "gA", primary(M.select_all))
  map("Add Cursor to All Matches", "x", "gB", primary(M.select_all))

  -- `Q` puts a cursor on each selected line at the cursor's column, so a block
  -- first moves the cursor to its left edge for `I`, or its right edge for `A`.
  local blockwise = vim.keycode("<C-v>")
  map("Insert at Start of Each Line", "x", "I", function()
    if vim.fn.mode() ~= blockwise then
      return "QI"
    end
    return (vim.fn.virtcol(".") > vim.fn.virtcol("v") and "O" or "") .. "Qi"
  end, { expr = true })
  map("Append at End of Each Line", "x", "A", function()
    if vim.fn.mode() ~= blockwise then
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

  map("Move to Prev Cursor", "n", "<Left>", rotate_or("<Left>", -1), { expr = true })
  map("Move to Next Cursor", "n", "<Right>", rotate_or("<Right>", 1), { expr = true })
  -- `c` is free of the other <localleader> groups (mkdnflow's n/i/d/a/p,
  -- venv-selector's v).
  map("Delete Main Cursor", "n", "<localleader>cd", primary(when_active(M.delete)))
  map("Align Cursors", "n", "<localleader>ca", primary(when_active(M.align)))
end

return M
