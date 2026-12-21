---Reads tasks from wrk. Each call runs the `wrk` CLI, which asks `wrk serve`.

local M = {}

local STATES = { "open", "in_progress", "blocked", "parked", "unreachable", "prepared", "done", "dropped" }
local LIMIT = 100000
local TIMEOUT_MS = 10000

---The environment wrk runs in, outside any agent session. Neovim opened as an
---agent's prompt editor inherits the agent's session, and `wrk show` of a
---session's bound task marks its comments read, which would keep them from
---waking the agent.
---@return table<string, string>
local function env()
  local e = vim.fn.environ()
  e.CLAUDE_CODE_SESSION_ID, e.WRK_SESSION = nil, nil
  return e
end

---Run wrk in `cwd`.
---@param args string[]
---@param cwd string
---@param on_exit? fun(out: vim.SystemCompleted)
---@return vim.SystemObj
local function run(args, cwd, on_exit)
  local cmd = vim.list_extend({ "wrk" }, args)
  return vim.system(cmd, { cwd = cwd, env = env(), clear_env = true, text = true, timeout = TIMEOUT_MS }, on_exit)
end

---The `data` of wrk's JSON envelope, or what wrk said went wrong.
---@param out vim.SystemCompleted
---@return table? data
---@return string? err
local function decode(out)
  local ok, envelope = pcall(vim.json.decode, out.stdout or "", { luanil = { object = true, array = true } })
  if ok and type(envelope) == "table" then
    if envelope.ok then
      return envelope.data
    end
    return nil, envelope.message
  end
  if out.code == 124 then
    return nil, "wrk timed out"
  end
  return nil, vim.trim(out.stderr ~= "" and out.stderr or "wrk exited " .. out.code)
end

---@param scope string[]
---@return string[]
local function find_args(scope)
  local args = { "find", "--json", "--all-machines", "--limit", tostring(LIMIT) }
  for _, state in ipairs(STATES) do
    vim.list_extend(args, { "--state", state })
  end
  return vim.list_extend(args, scope)
end

---Every task in every state, split between the repo `cwd` is in and the rest,
---each newest first. Outside a repo every task counts as `here`.
---@param cwd string
---@return { here: wrk-refs.Task[], other: wrk-refs.Task[] }? tasks
---@return string? err
function M.find(cwd)
  local here_run, all_run = run(find_args({}), cwd), run(find_args({ "--any-repo" }), cwd)
  local here, here_err = decode(here_run:wait())
  local all, all_err = decode(all_run:wait())
  if not (here and all) then
    return nil, here_err or all_err
  end

  local ids = {}
  for _, task in ipairs(here.tasks) do
    ids[task.id] = true
  end
  local other = vim.tbl_filter(function(task)
    return not ids[task.id]
  end, all.tasks)
  return { here = here.tasks, other = other }
end

---Read one task whole with `wrk show`, in the background.
---@param id string
---@param cwd string
---@param on_done fun(detail: wrk-refs.Detail) Called on the main loop.
function M.show(id, cwd, on_done)
  run(
    { "show", id, "--json" },
    cwd,
    vim.schedule_wrap(function(out)
      local data, err = decode(out)
      on_done(data or { error = err })
    end)
  )
end

return M
