-- A buffer's tree-sitter colors on some of its rows, read the way Neovim's
-- highlighter reads them, so the preview can paint copied lines the same.

local M = {}

---@class substitute-preview.Color
---@field col integer
---@field end_col integer
---@field group string
---@field priority integer

---The colors one language's `query` gives `row` of `buf`.
---@param query vim.treesitter.Query
---@param root TSNode
---@param buf integer
---@param row integer 0-indexed
---@param lang string
---@return substitute-preview.Color[]
local function row_colors(query, root, buf, row, lang)
  local width = #(vim.api.nvim_buf_get_lines(buf, row, row + 1, false)[1] or "")
  local found = {}
  for id, node, metadata in query:iter_captures(root, buf, row, row + 1) do
    local name = assert(query.captures[id], "a capture id names a capture")
    local start_row, start_col, end_row, end_col = node:range()
    if not name:find("^_") and name ~= "spell" and name ~= "nospell" and end_row >= row then
      found[#found + 1] = {
        col = start_row < row and 0 or start_col,
        end_col = end_row > row and width or end_col,
        group = ("@%s.%s"):format(name, lang),
        priority = tonumber(metadata.priority or metadata[id] and metadata[id].priority)
          or vim.hl.priorities.treesitter,
      }
    end
  end
  return found
end

---Tree-sitter colors on `rows` of `buf`, injected languages included, keyed by
---row. Empty when `buf` has no parser.
---@param buf integer
---@param rows integer[] 0-indexed, ascending.
---@return table<integer, substitute-preview.Color[]>
function M.colors(buf, rows)
  local colors = {}
  local first, last = rows[1], rows[#rows]
  local parser = first and vim.treesitter.get_parser(buf) or nil
  if not (parser and first and last) then
    return colors
  end
  parser:parse({ first, 0, last + 1, 0 })
  parser:for_each_tree(function(tree, ltree)
    local lang = ltree:lang()
    local query = vim.treesitter.query.get(lang, "highlights")
    if query then
      for _, row in ipairs(rows) do
        colors[row] = vim.list_extend(colors[row] or {}, row_colors(query, tree:root(), buf, row, lang))
      end
    end
  end)
  return colors
end

return M
