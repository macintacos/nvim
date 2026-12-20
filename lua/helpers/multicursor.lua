---Neovim's built-in multicursor, driven the way multicursor.nvim was. Adding a
---cursor leaves one where the primary cursor stands, moves the primary on, and
---turns 'follow' on, so later motions move every cursor and not just the primary.
---
---Cursors are extmarks in the `nvim.multicursor` namespace: setting one adds a
---cursor, deleting one removes it (`:h mcursor-api`).

local M = {}

local ns = vim.api.nvim_create_namespace("nvim.multicursor")
local align_ns = vim.api.nvim_create_namespace("helpers.multicursor.align")

---Whether the current buffer has cursors besides the primary.
---@return boolean
function M.active()
  return #vim.api.nvim_buf_get_extmarks(0, ns, 0, -1, { limit = 1 }) > 0
end

---Leave a cursor where the primary stands.
local function drop()
  local pos = vim.api.nvim_win_get_cursor(0)
  vim.api.nvim_buf_set_extmark(0, ns, pos[1] - 1, pos[2], {})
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
  local pos = vim.api.nvim_win_get_cursor(0)
  local primary = vim.api.nvim_buf_set_extmark(0, align_ns, pos[1] - 1, pos[2], {})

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

return M
