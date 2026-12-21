local M = {}

-- How long the first step waits for a picker to open before it runs anyway.
local WAIT_MS = 5000

---Start a picker and run `steps` against it in turn, then stop it.
---
---`MiniPick.start` blocks until the picker stops, so each step is a timer the
---picker's key loop runs while it waits for input — spaced out so the previous
---step's keys have been handled by the time the next one looks. The first step
---waits for a picker to open, since `start` may run a command before it opens
---one. `drive` returns once every step has run
---and the last picker has stopped, and raises a step's error after stopping it.
---@param start fun() Starts the picker, e.g. `function() MiniPick.start(opts) end`.
---@param steps fun()[]
function M.drive(start, steps)
  local i, waited, finished = 0, 0, false
  local failure ---@type string?
  local function step()
    if i == 0 and not MiniPick.is_picker_active() and waited < WAIT_MS then
      waited = waited + 10
      vim.defer_fn(step, 10)
      return
    end
    waited = 0
    i = i + 1
    if steps[i] then
      local ok, err = pcall(steps[i])
      if ok then
        vim.defer_fn(step, 50)
        return
      end
      failure = err
    end
    if MiniPick.is_picker_active() then
      MiniPick.stop()
    end
    finished = true
  end
  vim.defer_fn(step, 50)
  start()

  -- A step that closes the picker returns `start` early, and its last step would stop the next spec's picker.
  vim.wait(10000, function()
    return finished
  end)
  if failure then
    error(failure, 0)
  end
end

return M
