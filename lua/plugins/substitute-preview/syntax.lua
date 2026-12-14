-- A buffer's tree-sitter colors on some of its rows, read through the same
-- queries, ranges and priorities as Neovim's highlighter, so the preview can
-- paint copied lines the same.

local M = {}

---@class substitute-preview.Color
---@field col integer
---@field end_col integer
---@field group string
---@field priority integer

---The colors one language's `query` gives `row` of `buf`.
---@param tree { query: vim.treesitter.Query, root: TSNode, lang: string, buf: integer }
---@param row integer 0-indexed
---@param width integer the row's length in bytes
---@return substitute-preview.Color[]
local function row_colors(tree, row, width)
  local query, buf = tree.query, tree.buf
  local found = {}
  for id, node, metadata in query:iter_captures(tree.root, buf, row, row + 1) do
    local name = assert(query.captures[id], "a capture id names a capture")
    local range = vim.treesitter.get_range(node, buf, metadata[id])
    local start_row, start_col, end_row, end_col = range[1], range[2], range[4], range[5]
    if not name:find("^_") and name ~= "spell" and name ~= "nospell" and end_row >= row then
      found[#found + 1] = {
        col = start_row < row and 0 or start_col,
        end_col = end_row > row and width or end_col,
        group = ("@%s.%s"):format(name, tree.lang),
        priority = tonumber(metadata.priority or metadata[id] and metadata[id].priority)
          or vim.hl.priorities.treesitter,
      }
    end
  end
  return found
end

---Tree-sitter colors on `rows` of `buf`, injected languages included, keyed by
---row. Empty when `buf` has no parser or a language's highlights query fails.
---@param buf integer
---@param rows integer[] 0-indexed, ascending.
---@return table<integer, substitute-preview.Color[]>
function M.colors(buf, rows)
  local colors = {}
  if #rows == 0 then
    return colors
  end
  local parser = vim.treesitter.get_parser(buf)
  if not parser then
    return colors
  end

  local widths = {}
  for _, row in ipairs(rows) do
    widths[row] = #(vim.api.nvim_buf_get_lines(buf, row, row + 1, false)[1] or "")
  end

  parser:parse(vim.tbl_map(function(row)
    return { row, 0, row + 1, 0 }
  end, rows))
  parser:for_each_tree(function(tstree, ltree)
    local lang = ltree:lang()
    local ok, query = pcall(vim.treesitter.query.get, lang, "highlights")
    if not (ok and query) then
      return
    end
    local tree = { query = query, root = tstree:root(), lang = lang, buf = buf }
    local start_row, _, end_row = tree.root:range()
    for _, row in ipairs(rows) do
      if row >= start_row and row <= end_row then
        colors[row] = vim.list_extend(colors[row] or {}, row_colors(tree, row, widths[row]))
      end
    end
  end)
  return colors
end

return M
