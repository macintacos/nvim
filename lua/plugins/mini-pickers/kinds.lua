---Which LSP symbol kinds are worth listing, per filetype.
---
---Both symbol pickers and aerial.nvim's sidebar ask the same question — "what
---counts as an outline entry in this buffer?" — so they ask it here rather than
---each keeping its own rule.

local M = {}

-- Servers emit a symbol per table key, so without this a Lua file's outline is
-- mostly `[1]`, `[2]`, and `desc`.
local DECLARATIONS = {
  Class = true,
  Constant = true,
  Constructor = true,
  Enum = true,
  EnumMember = true,
  Event = true,
  Field = true,
  Function = true,
  Interface = true,
  Method = true,
  Module = true,
  Namespace = true,
  Package = true,
  Property = true,
  Struct = true,
  TypeParameter = true,
  Variable = true,
}

-- Data filetypes are exempt because there Object/Array/String *are* the
-- structure — the same carve-out the old snacks picker needed for toml.
local KEEP_EVERY_KIND = { toml = true, json = true, jsonc = true, yaml = true, markdown = true }

---Kinds the narrowed jump pickers list, regardless of filetype.
---@type table<string, true>
M.FUNCTIONS = { Function = true, Method = true }

---@type table<string, true>
M.VARIABLES = { Constant = true, Field = true, Property = true, Variable = true }

---Kinds to keep for `ft`, or `nil` to keep every kind.
---@param ft string
---@return table<string, true>?
function M.for_filetype(ft)
  if KEEP_EVERY_KIND[ft] then
    return nil
  end
  return vim.deepcopy(DECLARATIONS)
end

---The same rule as `for_filetype`, in the shape of aerial.nvim's `filter_kind`: `_`
---covers every filetype without a key, and `false` keeps every kind.
---@return table<string, string[]|false>
function M.by_filetype()
  ---@type table<string, string[]|false>
  local map = { _ = vim.tbl_keys(DECLARATIONS) }
  for ft in pairs(KEEP_EVERY_KIND) do
    map[ft] = false
  end
  return map
end

return M
