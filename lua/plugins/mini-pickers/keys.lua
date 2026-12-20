---The keys mini.pick reads.
---
---mini.pick reads every key with `getcharstr()`, which `vim.on_key` no longer
---sees on Neovim 0.13. A listener here sees each key as mini.pick reads it,
---before the picker acts on it.

local M = {}

---@type table<string, fun(key: string)>
local listeners = {}

local installed = false

---Route every key mini.pick reads through the listeners. Call before any picker
---opens: pickers register on MiniPickStart, once mini.pick already waits in a
---`getcharstr()` call whose key has to reach them too. mini.pick looks up
---`vim.fn.getcharstr` on every read; a caller that saved the function before
---this wrap bypasses the listeners.
function M.install()
  if installed then
    return
  end
  installed = true

  local getcharstr = vim.fn.getcharstr
  vim.fn.getcharstr = function(...)
    local key = getcharstr(...)
    if MiniPick and MiniPick.is_picker_active() then
      for _, fn in pairs(listeners) do
        fn(key)
      end
    end
    return key
  end
end

---Register `fn` under `name` to see each key mini.pick reads, or drop the
---listener of that name when `fn` is nil.
---@param name string
---@param fn? fun(key: string)
function M.on_key(name, fn)
  listeners[name] = fn
end

return M
