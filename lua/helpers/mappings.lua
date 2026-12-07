local M = {}

---Convenience function that wraps the given string with `<Cmd>` and `<CR>`.
---@param command string The command to wrap.
---@return string wrapped The command surrounded by `<Cmd>...<CR>`.
function M.Cmd(command)
  return "<Cmd>" .. command .. "<CR>"
end

---@class helpers.mappings.Opts
---@field buffer? integer|boolean         Buffer-local mapping. `true` = current buffer, integer = specific buffer.
---@field silent? boolean                 Suppress command-line output.
---@field remap? boolean                  Allow recursive remapping (default false, matching `vim.keymap.set`).
---@field expr? boolean                   Evaluate `rhs` as a Vim expression.
---@field nowait? boolean                 Don't wait for more keys after a match.
---@field script? boolean                 Remap only script-local mappings.
---@field unique? boolean                 Fail if a mapping already exists for `lhs`.
---@field replace_keycodes? boolean       For expr mappings, replace keycodes in the returned string (default true when `expr` is true).

---Create a key mapping with the description, mode, lhs, and rhs required up front.
---
---This is a thin, behavior-preserving wrapper over `vim.keymap.set`. Its only
---purpose is readability: putting `desc` first makes the mapping's intent
---visible at a glance, instead of being buried after a multi-line `rhs`.
---
---All four leading parameters are required positional arguments; omitting any
---of them raises a Lua error at the call site. Every field of
---`vim.keymap.set`'s `{opts}` except `desc` is supported via the trailing
---`opts` table.
---
---@param desc string                    Human-readable description (shown in which-key / `:verbose map`).
---@param mode string|string[]           Mode(s) the mapping applies to — e.g. `"n"`, `{ "n", "x" }`, `"i"`.
---@param lhs string                     Left-hand side — the key sequence to press.
---@param rhs string|function            Right-hand side — a Vim keystroke string or a Lua callback.
---@param opts? helpers.mappings.Opts    Remaining `vim.keymap.set` options.
function M.map(desc, mode, lhs, rhs, opts)
  opts = opts or {}
  vim.keymap.set(mode, lhs, rhs, {
    desc = desc,
    buffer = opts.buffer,
    silent = opts.silent,
    remap = opts.remap,
    expr = opts.expr,
    nowait = opts.nowait,
    script = opts.script,
    unique = opts.unique,
    replace_keycodes = opts.replace_keycodes,
  })
end

---@class helpers.mappings.BufferKey
---@field [1] string                     Left-hand side.
---@field [2] string|function            Right-hand side.
---@field desc string                    Human-readable description.
---@field icon wk.Icon|string            The key's icon in the which-key popup.
---@field mode? string|string[]          Mode(s) the mapping applies to; defaults to `"n"`.

---@class helpers.mappings.Group
---@field [1] string                     The prefix the keys share, such as `"<localleader>"`.
---@field group string                   The prefix's name in the which-key popup.
---@field icon wk.Icon|string            The prefix's icon in the which-key popup.

---Map `keys` in buffer `buf`, and give the prefix and every key their icons in which-key.
---@param buf integer                    Buffer the mappings belong to.
---@param group helpers.mappings.Group   The prefix, its name, and its icon.
---@param keys helpers.mappings.BufferKey[]
function M.buffer_group(buf, group, keys)
  local spec = { { group[1], group = group.group, icon = group.icon, buffer = buf } }
  for _, key in ipairs(keys) do
    M.map(key.desc, key.mode or "n", key[1], key[2], { buffer = buf, silent = true })
    spec[#spec + 1] = { key[1], mode = key.mode, icon = key.icon, buffer = buf }
  end

  -- which-key loads from a vim.schedule() queued at startup, so a callback queued
  -- after it finds which-key ready even when a buffer opens during startup.
  vim.schedule(function()
    local ok, wk = pcall(require, "which-key")
    if ok and vim.api.nvim_buf_is_valid(buf) then
      ---@cast wk -?
      wk.add(spec)
    end
  end)
end

return M
