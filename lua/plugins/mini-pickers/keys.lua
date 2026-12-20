---The keys mini.pick reads.
---
---mini.pick reads every key with `getcharstr()`, which `vim.on_key` no longer
---sees on Neovim 0.13. A listener here sees each key as mini.pick reads it,
---before the picker acts on it.

local M = {}

---@type table<string, fun(key: string)>
local listeners = {}

-- Wrapped as this module loads, not when a listener arrives: pickers register
-- on MiniPickStart, once mini.pick already waits in a `getcharstr()` call, and
-- the key that call returns has to reach them too.
local getcharstr = vim.fn.getcharstr
vim.fn.getcharstr = function(...)
  local key = getcharstr(...)
  for _, fn in pairs(listeners) do
    fn(key)
  end
  return key
end

---Register `fn` under `name` to see each key mini.pick reads, or drop the
---listener of that name when `fn` is nil.
---@param name string
---@param fn? fun(key: string)
function M.on_key(name, fn)
  listeners[name] = fn
end

return M
