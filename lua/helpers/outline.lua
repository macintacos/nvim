---The symbol outline: aerial.nvim's sidebar at the editor's right edge.
local M = {}

---@param item aerial.Symbol
---@param lnum integer
---@param col integer 0-based
---@return boolean
local function starts_after(item, lnum, col)
  return item.lnum > lnum or (item.lnum == lnum and item.col > col)
end

---@param item aerial.Symbol
---@param lnum integer
---@param col integer 0-based
---@return boolean
local function ends_before(item, lnum, col)
  return item.end_lnum < lnum or (item.end_lnum == lnum and item.end_col < col)
end

---The outline's row for a cursor: the innermost symbol around it, or between symbols
---the top-level one above. Stands in for aerial's own, which takes the last symbol to
---start above the cursor: in a function's body, the function's last parameter.
---@param symbols aerial.BufData
---@param lnum integer
---@param col integer 0-based
---@param include_hidden? boolean Count the rows of collapsed symbols too.
---@return aerial.CursorPosition? # nil without symbols
local function position(symbols, lnum, col, include_hidden)
  -- Left of the line's text, the cursor is on what the text starts.
  local line = vim.api.nvim_buf_get_lines(symbols.bufnr, lnum - 1, lnum, false)[1] or ""
  col = math.max(col, #line:match("^%s*"))

  ---@type aerial.CursorPosition?
  local found
  local row = 0
  for _, item in symbols:iter({ skip_hidden = not include_hidden }) do
    row = row + 1
    if starts_after(item, lnum, col) then
      return found or { lnum = 1, closest_symbol = item, relative = "above" }
    end
    local around = not ends_before(item, lnum, col)
    if around or item.level == 0 then
      found = {
        lnum = row,
        closest_symbol = item,
        exact_symbol = around and item or nil,
        relative = item.lnum == lnum and item.col == col and "exact" or "below",
      }
    end
  end
  return found
end

---aerial.nvim, loading it on the first call.
---@return table aerial
local function load()
  if not package.loaded.aerial then
    vim.cmd.packadd("aerial.nvim")
    require("aerial").setup({
      -- The language server first, so the outline matches the <leader>ji picker.
      backends = { "lsp", "treesitter", "markdown", "asciidoc", "man" },
      filter_kind = require("plugins.mini-pickers.kinds").by_filetype(),
      -- One outline at the editor's right edge, following the focused window.
      attach_mode = "global",
      layout = {
        default_direction = "right",
        placement = "edge",
        -- Fixed, so the code beside it doesn't reflow with each file's longest name.
        resize_to_content = false,
        width = 0.2,
        min_width = 24,
        max_width = 44,
        win_opts = {
          cursorcolumn = false,
          cursorline = true,
          -- A cell of margin off the separator.
          statuscolumn = " ",
        },
      },
      highlight_mode = "last",
      show_guides = true,
      get_highlight = function(symbol, is_icon)
        if is_icon then
          return (select(2, MiniIcons.get("lsp", symbol.kind)))
        end
      end,
    })
    require("aerial.window").get_symbol_position = position

    -- Aerial follows "No symbols" with why each backend found none, which the sidebar
    -- cuts short. :AerialInfo lists the same.
    local util = require("aerial.util")
    local render_centered = util.render_centered_text
    util.render_centered_text = function(buf, text)
      render_centered(buf, type(text) == "table" and text[1] or text)
    end
  end
  return require("aerial")
end

---Focus the outline, opening it if it's closed, or close it from inside.
function M.toggle()
  if vim.bo.filetype == "aerial" then
    load().close()
  else
    load().open()
  end
end

---The window whose file `win` shows the symbols of, or `win` itself when it isn't the outline.
---@param win integer
---@return integer
function M.source_win(win)
  local source = vim.bo[vim.api.nvim_win_get_buf(win)].filetype == "aerial" and vim.w[win].source_win
  return source and vim.api.nvim_win_is_valid(source) and source or win
end

---Show the outline's selected symbol in the window it outlines, keeping focus in the
---outline. Does nothing on the row of the symbol the code's cursor is already in, so
---focusing the outline leaves that cursor where it was.
function M.reveal()
  local outline = vim.api.nvim_get_current_win()
  local win = M.source_win(outline)
  -- Until its first render, the outline's cursor isn't on a symbol yet.
  if not vim.b.rendered or vim.api.nvim_win_get_buf(win) ~= vim.b.source_buffer then
    return
  end

  local symbols = require("aerial.data").get_or_create(0)
  local row = vim.api.nvim_win_get_cursor(outline)[1]
  local item, current = symbols:item(row), symbols.positions[win]
  if not item or (current and current.lnum == row) then
    return
  end

  local name = item.selection_range or item
  vim.api.nvim_win_call(win, function()
    -- One jumplist entry for the whole trip, where the cursor was before it.
    if not vim.deep_equal(vim.w.outline_revealed, vim.api.nvim_win_get_cursor(0)) then
      vim.cmd("normal! m'")
    end
    vim.api.nvim_win_set_cursor(0, { name.lnum, name.col })
    vim.w.outline_revealed = vim.api.nvim_win_get_cursor(0)
    vim.cmd("normal! zz")
  end)
  require("dropbar.utils").bar.exec("update", { win = win })

  -- Marked here rather than by aerial's update_position, which would move the outline's
  -- cursor too, trapping it where two symbols start at the same place.
  symbols.positions[win] = { lnum = row, closest_symbol = item, exact_symbol = item, relative = "exact" }
  symbols.last_win = win
  require("aerial.render").update_highlights(0)
end

return M
