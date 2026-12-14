-- Preview a `:substitute` as it's typed: a float across the foot of the editor
-- lists every line it changes, in the file's own colors, with each match struck
-- through and its replacement after it.

local parse = require("plugins.substitute-preview.parse")
local syntax = require("plugins.substitute-preview.syntax")

local M = {}

local NS = vim.api.nvim_create_namespace("SubstitutePreview")

---The most screen rows the float takes, wrapped rows included.
---@type integer
local MAX_ROWS = 20

---@class substitute-preview.Plan
---@field first integer 1-based first line of the range.
---@field last integer
---@field regex string
---@field replacement string? Nil to preview the matches only.
---@field global boolean

---@class substitute-preview.Row
---@field lnum integer The source line it shows, 1-based.
---@field text string
---@field changes substitute-preview.Change[]

---@class substitute-preview.View
---@field rows substitute-preview.Row[]
---@field title string
---@field lines integer Every line the substitute changes, shown or not.
---@field message [string, string]? Text and highlight group shown in place of rows.

---The open float, the source line each of its rows shows, for its gutter, the
---gutter's digit width (0 while a message shows), and the command line it last
---previewed.
---@type { win: integer?, lnums: integer[], width: integer, cmdline: string? }
local state = { lnums = {}, width = 0 }

---@param n integer
---@param one string
---@param many string
---@return string
local function count(n, one, many)
  return ("%d %s"):format(n, n == 1 and one or many)
end

---What the substitute on `cmdline` would do to the current buffer, or nil when
---`cmdline` isn't a substitute with a pattern yet.
---@param cmdline string
---@return substitute-preview.Plan?
local function plan(cmdline)
  local ok, cmd = pcall(vim.api.nvim_parse_cmd, cmdline, {})
  if not ok or cmd.cmd ~= "substitute" or not (cmd.args and cmd.args[1]) then
    return nil
  end
  local typed = parse.arguments(cmdline, cmd.args)
  local args = typed and parse.args(typed)
  if not args then
    return nil
  end

  -- An empty pattern reuses the last search, once the replacement is under way.
  local pattern = args.pattern
  if pattern == "" and args.replacement then
    pattern = vim.fn.getreg("/") --[[@as string]]
  end
  if pattern == "" then
    return nil
  end

  local range = cmd.range or {}
  local first = range[1] or vim.fn.line(".")
  local last = range[2] or first
  if args.count then
    first, last = last, math.min(last + args.count - 1, vim.api.nvim_buf_line_count(0))
  end
  return {
    first = math.min(first, last),
    last = math.max(first, last),
    regex = parse.regex(pattern, args.flags, { ignorecase = vim.o.ignorecase, smartcase = vim.o.smartcase }),
    replacement = parse.replacement(args),
    global = parse.is_global(args.flags, vim.o.gdefault),
  }
end

---The rows of `buf` that `p` changes, at most `limit` of them, and its match and
---line counts over the whole range. Raises on a pattern Vim can't compile.
---@param buf integer
---@param p substitute-preview.Plan
---@param limit integer
---@return substitute-preview.Row[] rows
---@return integer matches
---@return integer lines
local function collect(buf, p, limit)
  local rows, matches, lines = {}, 0, 0
  local regex = vim.regex(p.regex)
  for i, text in ipairs(vim.api.nvim_buf_get_lines(buf, p.first - 1, p.last, false)) do
    if regex:match_str(text) then
      lines = lines + 1
      if #rows < limit then
        local changes = parse.changes(text, p.regex, p.replacement, p.global)
        matches = matches + #changes
        rows[#rows + 1] = { lnum = p.first + i - 1, text = text, changes = changes }
      else
        -- Past the rows the float shows, only the count matters.
        matches = matches + (p.global and #parse.changes(text, p.regex, nil, true) or 1)
      end
    end
  end
  return rows, matches, lines
end

---What the float shows for `p` on `buf`: the changed rows under a count of them,
---or a message when nothing matches or the pattern doesn't compile.
---@param buf integer
---@param p substitute-preview.Plan
---@param limit integer
---@return substitute-preview.View
local function build(buf, p, limit)
  local atom = parse.unpreviewable(p.regex)
  if atom then
    return { rows = {}, title = "", lines = 0, message = { (" %s can't be previewed"):format(atom), "Comment" } }
  end
  local ok, rows, matches, lines = pcall(collect, buf, p, limit)
  if not ok then
    local err = tostring(rows)
    return { rows = {}, title = "", lines = 0, message = { " " .. (err:match("E%d+: .*") or err), "DiagnosticError" } }
  end
  if matches == 0 then
    local span = p.first == p.last and ("on line %d"):format(p.first) or ("in lines %d–%d"):format(p.first, p.last)
    return { rows = {}, title = "", lines = 0, message = { " No matches " .. span, "Comment" } }
  end
  return {
    rows = rows,
    title = (" %s on %s "):format(count(matches, "match", "matches"), count(lines, "line", "lines")),
    lines = lines,
  }
end

---The group of the highest-priority color over byte `col`.
---@param colors substitute-preview.Color[]
---@param col integer
---@return string?
local function color_at(colors, col)
  local best
  for _, color in ipairs(colors) do
    if color.col <= col and col < color.end_col and (not best or color.priority >= best.priority) then
      best = color
    end
  end
  return best and best.group
end

---Mark each of `changes` on `row` of `buf`: a lone match on the match band, or
---a match struck through with its replacement inserted after it, in the color
---the match had.
---@param buf integer
---@param row integer 0-indexed
---@param changes substitute-preview.Change[]
---@param colors substitute-preview.Color[] The row's syntax colors.
local function mark_changes(buf, row, changes, colors)
  local priority = vim.hl.priorities.user
  for _, change in ipairs(changes) do
    if not change.text then
      vim.api.nvim_buf_set_extmark(buf, NS, row, change.col, {
        end_col = change.end_col,
        hl_group = "SubstitutePreviewMatch",
        priority = priority,
      })
    else
      if change.end_col > change.col then
        vim.api.nvim_buf_set_extmark(buf, NS, row, change.col, {
          end_col = change.end_col,
          hl_group = "SubstitutePreviewDelete",
          priority = priority,
        })
      end
      if change.text ~= "" then
        local color = color_at(colors, change.col)
        vim.api.nvim_buf_set_extmark(buf, NS, row, change.end_col, {
          -- `\r` in the replacement expands to CR, which breaks the line, and `\n`
          -- to NL, which `:s` writes as a NUL. Inline text can show neither.
          virt_text = {
            {
              (change.text:gsub("[\r\n]", { ["\r"] = "⏎", ["\n"] = "^@" })),
              color and { color, "SubstitutePreviewAdd" } or "SubstitutePreviewAdd",
            },
          },
          virt_text_pos = "inline",
          priority = priority,
        })
      end
    end
  end
end

---Write `view` into the float's buffer `buf`, its rows in the colors their lines
---have in `src`.
---@param buf integer
---@param src integer
---@param view substitute-preview.View
local function fill(buf, src, view)
  vim.api.nvim_buf_clear_namespace(buf, NS, 0, -1)
  if view.message then
    vim.api.nvim_buf_set_lines(buf, 0, -1, false, { view.message[1] })
    vim.api.nvim_buf_set_extmark(buf, NS, 0, 0, { end_col = #view.message[1], hl_group = view.message[2] })
    return
  end

  vim.bo[buf].tabstop = vim.bo[src].tabstop
  vim.api.nvim_buf_set_lines(
    buf,
    0,
    -1,
    false,
    vim.tbl_map(function(row)
      return row.text
    end, view.rows)
  )
  local colors = syntax.colors(
    src,
    vim.tbl_map(function(row)
      return row.lnum - 1
    end, view.rows)
  )
  for i, row in ipairs(view.rows) do
    local row_colors = colors[row.lnum - 1] or {}
    for _, color in ipairs(row_colors) do
      vim.api.nvim_buf_set_extmark(buf, NS, i - 1, color.col, {
        end_col = color.end_col,
        hl_group = color.group,
        priority = color.priority,
      })
    end
    mark_changes(buf, i - 1, row.changes, row_colors)
  end
end

---Where the float sits: across the editor's foot, just above the statusline.
---@param height integer
---@param title string
---@return vim.api.keyset.win_config
local function placement(height, title)
  return {
    relative = "editor",
    anchor = "SW",
    row = vim.o.lines - vim.o.cmdheight - (vim.o.laststatus == 0 and 0 or 1),
    col = 0,
    width = vim.o.columns - 2,
    height = height,
    title = title,
  }
end

---Draw the float as it now stands. CmdlineChanged fires after 'inccommand' has
---drawn its preview, and Neovim ignores redraws while that preview shows, so
---also set the command line to itself once the event is over: Neovim then
---previews it again, and that redraw takes the float in.
local function redraw()
  vim.cmd.redraw()
  vim.schedule(function()
    if vim.fn.getcmdtype() == ":" then
      vim.fn.setcmdline(vim.fn.getcmdline(), vim.fn.getcmdpos())
    end
  end)
end

---How many of `win`'s rows fit whole in `limit` screen rows, at least one, and
---the screen rows they take once wrapped.
---@param win integer
---@param limit integer
---@return integer rows
---@return integer height
local function fit(win, limit)
  local rows, height = 0, 0
  for row = 0, vim.api.nvim_buf_line_count(vim.api.nvim_win_get_buf(win)) - 1 do
    local wrapped = vim.api.nvim_win_text_height(win, { start_row = row, end_row = row }).all
    if rows > 0 and height + wrapped > limit then
      break
    end
    rows, height = rows + 1, height + wrapped
  end
  return rows, height
end

---Show `view` of `src` in the float, opening it if it's closed.
---@param src integer
---@param view substitute-preview.View
---@param limit integer The most rows the float may take.
local function show(src, view, limit)
  state.lnums = vim.tbl_map(function(row)
    return row.lnum
  end, view.rows)
  state.width = view.message and 0 or #tostring(state.lnums[#state.lnums])

  local win = state.win and vim.api.nvim_win_is_valid(state.win) and state.win or nil
  local buf = win and vim.api.nvim_win_get_buf(win) or vim.api.nvim_create_buf(false, true)
  fill(buf, src, view)

  local config = placement(vim.api.nvim_buf_line_count(buf), view.title)
  if win then
    vim.api.nvim_win_set_config(win, config)
  else
    win = vim.api.nvim_open_win(
      buf,
      false,
      vim.tbl_extend("force", config, { style = "minimal", focusable = false, noautocmd = true })
    )
    vim.bo[buf].bufhidden = "wipe"
    vim.wo[win].wrap = true
    vim.wo[win].breakindent = true
    vim.wo[win].statuscolumn = "%{%v:lua.require'plugins.substitute-preview'.gutter()%}"
    -- 'hlsearch' paints the pattern's matches in every window, over extmarks of
    -- any priority, so it would hide the bands. The group mapped to is empty.
    -- Keep SubstitutePreviewMatch's fallback in lua/config/highlights.lua off
    -- these groups, or it goes blank too.
    vim.wo[win].winhighlight = "Search:SubstitutePreviewNone,CurSearch:SubstitutePreviewNone,"
      .. "IncSearch:SubstitutePreviewNone"
    state.win = win
  end

  local shown, height = fit(win, limit)
  vim.api.nvim_buf_set_lines(buf, shown, -1, false, {})
  local hidden = view.lines - (view.message and 0 or shown)
  vim.api.nvim_win_set_config(win, {
    height = height,
    footer = hidden > 0 and (" %s "):format(count(hidden, "more line", "more lines")) or "",
    footer_pos = "right",
  })
  redraw()
end

---Close the float.
function M._close()
  if state.win and vim.api.nvim_win_is_valid(state.win) then
    vim.api.nvim_win_close(state.win, true)
  end
  state.win, state.cmdline = nil, nil
end

---Preview the substitute on `cmdline` over the current buffer, or close the
---float when `cmdline` isn't one.
---@param cmdline string
function M._update(cmdline)
  -- The redraw sets the command line to itself, which fires CmdlineChanged again.
  if cmdline == state.cmdline then
    return
  end
  state.cmdline = cmdline

  local p = plan(cmdline)
  if not p then
    if state.win then
      M._close()
      redraw()
    end
    return
  end

  local src = vim.api.nvim_get_current_buf()
  -- A short editor caps it lower, after the top row, the statusline, the command
  -- line, and the float's border.
  local limit = math.max(1, math.min(MAX_ROWS, vim.o.lines - vim.o.cmdheight - 4))
  show(src, build(src, p, limit), limit)
end

---'statuscolumn' of the float: each row's source line number, ending in the
---editor's own separator. Blank on wrapped rows, and only padding by a message.
---@return string
function M.gutter()
  if state.width == 0 then
    return " "
  end
  local lnum = vim.v.virtnum == 0 and state.lnums[vim.v.lnum] or ""
  return ("%%#LineNr# %" .. state.width .. "s ▏"):format(lnum)
end

---Preview every `:substitute` typed on the command line.
function M.setup()
  local group = vim.api.nvim_create_augroup("SubstitutePreview", { clear = true })

  -- Redraws the preview from the command line as typed. Fires on every edit of
  -- a `:` command line; the float closes once the line stops being a substitute.
  vim.api.nvim_create_autocmd("CmdlineChanged", {
    group = group,
    pattern = ":",
    desc = "Preview the substitute being typed",
    callback = function()
      M._update(vim.fn.getcmdline())
    end,
  })

  -- Closes the preview when the command line closes, whether the substitute
  -- ran or was cancelled.
  vim.api.nvim_create_autocmd("CmdlineLeave", {
    group = group,
    pattern = ":",
    desc = "Close the substitute preview",
    callback = M._close,
  })
end

return M
