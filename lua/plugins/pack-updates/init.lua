--- Asynchronous plugin update checker for vim.pack.
---
--- Compares the checked-out revision of each plugin vim.pack manages against
--- its remote ref using `git ls-remote`. The network calls run off the main
--- loop via `vim.system()`; only their result callbacks run on it.
---
--- Results are cached to disk for 24 hours. The cache is invalidated
--- when the lock file is modified (e.g. after `vim.pack.update()`),
--- triggering a fresh check on next startup.
---
--- Usage:
---   require("plugins.pack-updates").check()  -- kick off async check (respects cache)
---   require("plugins.pack-updates").update_count()  -- 0 until check completes
---   require("plugins.pack-updates").spinner_frame()  -- current spinner char or nil

local M = {}

local MAX_CONCURRENT = 10 -- max parallel git ls-remote processes
local CACHE_TTL = 86400 -- 24 hours in seconds
local SPINNER_FRAMES = { "⠋", "⠙", "⠹", "⠸", "⠼", "⠴", "⠦", "⠧", "⠇", "⠏" }
local SPINNER_INTERVAL_MS = 80
local CACHE_PATH = vim.fn.stdpath("cache") .. "/pack-updates-cache.json"

---@type integer Number of plugins whose remote ref differs from the checked-out rev
local count = 0

---@type vim.async.Task<integer...>? The running check, nil when idle
local checking = nil

---@type integer Current spinner frame index (1-based)
local spinner_idx = 1

---@type uv.uv_timer_t? Active spinner timer handle
local spinner_timer = nil

---@class PackUpdateCache
---@field checked_at integer Unix timestamp of last check
---@field count integer Number of outdated plugins at last check

---@class PackUpdateLookup
---@field src string Remote to query.
---@field rev string Revision checked out on disk.
---@field refs string[] Remote refs whose first match is the update target.

---@return PackUpdateCache?
local function read_cache()
  local f = io.open(CACHE_PATH, "r")
  if not f then
    return nil
  end
  local data = f:read("*a")
  f:close()
  local ok, decoded = pcall(vim.json.decode, data)
  if not ok or type(decoded) ~= "table" or type(decoded.checked_at) ~= "number" or type(decoded.count) ~= "number" then
    return nil
  end
  return decoded
end

---@param update_count integer
local function write_cache(update_count)
  ---@type PackUpdateCache
  local cache = { checked_at = os.time(), count = update_count }
  local f = io.open(CACHE_PATH, "w")
  if not f then
    return
  end
  f:write(vim.json.encode(cache))
  f:close()
end

--- Check whether the cache is still valid. The cache is valid when:
--- 1. It exists and can be decoded
--- 2. It was written less than 24 hours ago
--- 3. The lock file hasn't been modified since the cache was written
---@return boolean valid
---@return PackUpdateCache? cache The cached data if valid
local function cache_is_valid()
  local cache = read_cache()
  if not cache then
    return false, nil
  end

  if (os.time() - cache.checked_at) >= CACHE_TTL then
    return false, nil
  end

  local stat = vim.uv.fs_stat(vim.o.packlockfile)
  if stat and stat.mtime.sec > cache.checked_at then
    return false, nil
  end

  return true, cache
end

--- Read the revision checked out on disk. vim.pack keeps plugins on a
--- detached HEAD, so `.git/HEAD` holds the bare SHA.
---@param plugin_dir string
---@return string?
local function installed_rev(plugin_dir)
  local f = io.open(plugin_dir .. "/.git/HEAD", "r")
  if not f then
    return nil
  end
  local rev = f:read("*l")
  f:close()
  return rev
end

--- The remote refs that name `version`'s update target: HEAD for the default
--- branch, the branch or tag a string pins, and none for a version range, which
--- would need every tag resolved.
---@param version (string|vim.VersionRange)?
---@return string[]?
local function remote_refs(version)
  if version == nil then
    return { "HEAD" }
  elseif type(version) == "string" then
    return { "refs/heads/" .. version, "refs/tags/" .. version }
  end
end

--- Select the installed plugins whose remote ref we can name.
---@param plugins vim.pack.PlugData[]
---@return PackUpdateLookup[]
local function build_queue(plugins)
  local queue = {}
  for _, plugin in ipairs(plugins) do
    -- Baseline is the checkout, not the lockfile rev: that's what vim.pack.update()
    -- diffs against, and the lockfile can lag it.
    local rev, refs = installed_rev(plugin.path), remote_refs(plugin.spec.version)
    if rev and refs then
      table.insert(queue, { src = plugin.spec.src, rev = rev, refs = refs })
    end
  end
  return queue
end

--- Whether `lookup`'s remote ref resolves to a commit other than its checkout.
--- A failed lookup, such as when offline, counts as current.
---@async
---@param lookup PackUpdateLookup
---@return boolean
local function has_update(lookup)
  -- A stalled remote times out with code 124 rather than holding its slot forever.
  local result = vim.async.await(
    3,
    vim.system,
    { "git", "ls-remote", lookup.src, unpack(lookup.refs) },
    { timeout = 30000 }
  )
  if result.code ~= 0 then
    return false
  end
  local remote_rev = (result.stdout or ""):match("^(%x+)")
  return remote_rev ~= nil and remote_rev ~= lookup.rev
end

--- Count the queued plugins with an update, looking up at most MAX_CONCURRENT at a time.
---@async
---@param queue PackUpdateLookup[]
---@return integer
local function count_updates(queue)
  local slots = vim.async.semaphore(MAX_CONCURRENT)
  ---@type vim.async.Task<boolean...>[]
  local lookups = vim.tbl_map(function(lookup)
    return vim.async.run(function()
      return slots:with(function()
        return has_update(lookup)
      end)
    end)
  end, queue)
  local n = 0
  for _, task in ipairs(lookups) do
    if
      vim.async.await(task) --[[@as boolean]]
    then
      n = n + 1
    end
  end
  return n
end

-- Start the braille spinner animation in the statusline.
-- Cycles through SPINNER_FRAMES on a repeating timer, redrawing
-- the statusline on each tick. spinner_timer doubles as the
-- "is checking" flag — nil means idle.
local function start_spinner()
  if spinner_timer then
    return
  end
  spinner_idx = 1
  spinner_timer = assert(vim.uv.new_timer())
  spinner_timer:start(
    0,
    SPINNER_INTERVAL_MS,
    vim.schedule_wrap(function()
      spinner_idx = (spinner_idx % #SPINNER_FRAMES) + 1
      vim.cmd.redrawstatus()
    end)
  )
end

local function stop_spinner()
  if not spinner_timer then
    return
  end
  spinner_timer:stop()
  spinner_timer:close()
  spinner_timer = nil
end

--- Return the current spinner frame character, or nil if not spinning.
---@return string?
function M.spinner_frame()
  if not spinner_timer then
    return nil
  end
  return SPINNER_FRAMES[spinner_idx]
end

--- Compare each plugin's checkout against the remote ref its version tracks.
--- Respects the 24-hour cache — skips network calls if a recent
--- check result is available and the lock file hasn't changed.
--- Pass `force = true` to bypass the cache and always hit the network.
--- Runs `git ls-remote` asynchronously, batched to at most MAX_CONCURRENT
--- concurrent processes. Triggers a statusline redraw on completion.
---@param force? boolean Skip cache validation and always check remote
function M.check(force)
  if not force then
    local valid, cache = cache_is_valid()
    if valid and cache then
      count = cache.count
      vim.cmd.redrawstatus()
      return
    end
  end

  start_spinner()

  -- info = false skips the git calls vim.pack would run, and block on, for every plugin.
  local queue = build_queue(vim.pack.get(nil, { info = false }))

  if checking then
    checking:close()
  end
  local task = vim.async.run(count_updates, queue)
  checking = task

  -- on_complete may fire in a fast context. A check a newer one closed completes
  -- too, and must leave the newer check's spinner and result alone.
  task:on_complete(vim.schedule_wrap(function(err, n)
    if checking ~= task then
      return
    end
    checking = nil
    stop_spinner()
    if err then
      vim.notify("pack-updates: check failed: " .. tostring(err), vim.log.levels.ERROR)
    else
      count = n
      write_cache(n)
    end
    vim.cmd.redrawstatus()
  end))
end

--- Force a fresh check each time vim.pack finishes applying updates, so the
--- count drops as soon as they land instead of on the next startup.
function M.recheck_on_update()
  local group = vim.api.nvim_create_augroup("pack_updates_recheck", {})
  local updated = false

  -- Fires once per plugin as vim.pack checks it out. Only note it: the batch
  -- is still running, so other checkouts may not be on disk yet.
  vim.api.nvim_create_autocmd("PackChanged", {
    group = group,
    callback = function(ev)
      if ev.data.kind == "update" then
        updated = true
      end
    end,
  })

  -- vim.pack reports status "success" when a whole batch finishes — the first
  -- point every checkout in it is on disk. Batches that only downloaded
  -- (before the confirm buffer opens) changed nothing, so skip those.
  vim.api.nvim_create_autocmd("Progress", {
    group = group,
    pattern = "vim.pack",
    callback = function(ev)
      if updated and ev.data.status == "success" then
        updated = false
        M.check(true)
      end
    end,
  })
end

--- Return the number of plugins with available updates.
---@return integer
function M.update_count()
  return count
end

M._cache_is_valid = cache_is_valid
M._cache_path = CACHE_PATH

return M
