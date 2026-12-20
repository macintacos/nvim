-- Persistent path -> filetype map, stored as JSON on disk.
-- Kept separate from init.lua so the disk round-trip is testable in isolation
-- (no Snacks / vim.bo coupling).
local M = {}

---Default on-disk store location. Lives in stdpath("state") — the XDG home for
---persistent, non-regenerable user data (unlike "cache", which may be wiped).
---The distinct "ftchooser" name avoids collisions with other tooling.
---@return string
function M.path()
  return vim.fs.joinpath(vim.fn.stdpath("state") --[[@as string]], "ftchooser.json")
end

---Read the path->ft map from `file`. Missing or corrupt file yields {}.
---@param file string
---@return table<string, string>
function M.load(file)
  local fd = io.open(file, "r")
  if not fd then
    return {}
  end
  local content = fd:read("*a")
  fd:close()
  local ok, data = pcall(vim.json.decode, content)
  if not ok or type(data) ~= "table" then
    return {}
  end
  return data
end

---Replace `file` with `map` encoded as JSON, creating the directory it sits in.
---@param file string
---@param map table<string, string>
---@return boolean written
function M.save(file, map)
  -- `mkdir` raises rather than returning false when the parent cannot be written.
  if not pcall(vim.fs.mkdir, vim.fs.dirname(file), { parents = true }) then
    return false
  end

  -- Written beside the file and renamed over it, so a failed write leaves the last
  -- good copy standing.
  local tmp = file .. ".tmp"
  local fd = io.open(tmp, "w")
  if not fd then
    return false
  end
  if not (fd:write(vim.json.encode(map)) and fd:close() and os.rename(tmp, file)) then
    os.remove(tmp)
    return false
  end
  return true
end

---Remember `ft` for `key` in the store at `file`.
---@param file string
---@param key string
---@param ft string
---@return boolean written
function M.set(file, key, ft)
  local map = M.load(file)
  map[key] = ft
  return M.save(file, map)
end

---Look up the remembered filetype for `key` (nil if none).
---@param file string
---@param key string
---@return string?
function M.get(file, key)
  return M.load(file)[key]
end

return M
