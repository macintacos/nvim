---What the wrk picker draws and inserts, from the tasks wrk prints: list rows,
---the preview, the keybar, and the text each key puts at the `@@`.

local M = {}

---A task as `wrk find --json` prints it; `wrk show --json` adds `wrk-refs.Detail`.
---@class wrk-refs.Task
---@field id string
---@field key? string A tracker key, such as `linear:EXC-2768` or `jira:SERVER-1234`.
---@field url? string The tracker key's URL.
---@field goal string
---@field state string
---@field phase string
---@field reason? string
---@field repo? string
---@field branch? string
---@field pr? string
---@field focus? string

---@class wrk-refs.Criterion
---@field id string
---@field body string
---@field met boolean

---What `wrk show --json` adds to a task, or the error it gave.
---@class wrk-refs.Detail
---@field criteria? wrk-refs.Criterion[]
---@field refs? { ref: string }[]
---@field relations? { kind: string, other: string, other_key?: string, other_goal?: string }[]
---@field comments? { kind: string, body: string }[]
---@field error? string

---Lines for a buffer and the highlights on them.
---@class wrk-refs.Lines
---@field lines string[]
---@field hls [integer, integer, integer, string][] Row, start byte, end byte, group; rows and bytes from 0.

---@class wrk-refs.Row
---@field task wrk-refs.Task
---@field text string What mini.pick matches and draws: the ticket column, then the goal.
---@field group "here"|"other" Whether the task is in Neovim's repo.

---@class wrk-refs.Mark
---@field icon string
---@field hl string

---@class wrk-refs.Value
---@field text string
---@field label string What the copy notification calls it.

---@class wrk-refs.KeyLabel
---@field key string How the keybar writes the key.
---@field label string

---@type table<string, wrk-refs.Mark>
local STATES = {
  in_progress = { icon = vim.fn.nr2char(0xf41b), hl = "DiagnosticInfo" },
  prepared = { icon = vim.fn.nr2char(0xf500), hl = "DiagnosticInfo" },
  open = { icon = vim.fn.nr2char(0xf4e7), hl = "MiniPickNormal" },
  blocked = { icon = vim.fn.nr2char(0xf479), hl = "DiagnosticError" },
  unreachable = { icon = vim.fn.nr2char(0xf468), hl = "DiagnosticError" },
  parked = { icon = vim.fn.nr2char(0xf43a), hl = "DiagnosticWarn" },
  done = { icon = vim.fn.nr2char(0xf41d), hl = "DiagnosticOk" },
  dropped = { icon = vim.fn.nr2char(0xf517), hl = "Comment" },
}

---@type wrk-refs.Mark
local MET = { icon = vim.fn.nr2char(0xf49e), hl = "DiagnosticOk" }
---@type wrk-refs.Mark
local UNMET = { icon = vim.fn.nr2char(0xf4aa), hl = "Comment" }

local GAP = "  "
local DOT = " · "

---The task state's icon and color, as wrk's dashboard draws it.
---@param state string
---@return wrk-refs.Mark
function M.state(state)
  return STATES[state] or STATES.open
end

---The tracker key without its tracker, such as `EXC-2768`; nil when the task has none.
---@param task { key?: string }
---@return string?
function M.ticket(task)
  return task.key and (task.key:match("^%w+:(.+)$") or task.key)
end

---The text each normal-mode key puts at the `@@`, by key; a key with nothing to give is absent.
---@param task wrk-refs.Task
---@return table<string, wrk-refs.Value>
function M.values(task)
  local ticket = M.ticket(task)
  local values = {
    ["<CR>"] = ticket and { text = ticket, label = "ticket ID" } or { text = task.id, label = "wrk ID" },
    t = { text = task.goal, label = "title" },
    w = { text = task.id, label = "wrk ID" },
  }
  if task.url then
    values.u = { text = task.url, label = "ticket URL" }
    values.m = { text = ("[%s](%s)"):format(ticket, task.url), label = "markdown link" }
  end
  return values
end

---A criterion as an agent finds it: `wrk show <task>` lists it by this ID.
---@param task wrk-refs.Task
---@param criterion wrk-refs.Criterion
---@return string
function M.criterion_ref(task, criterion)
  return ("%s criterion %s"):format(task.key or task.id, criterion.id)
end

---@param text string
---@param width integer
---@return string
local function pad(text, width)
  return text .. (" "):rep(width - vim.api.nvim_strwidth(text))
end

---The picker's rows: Neovim's repo's tasks, then the rest, each a ticket column and the goal.
---@param here wrk-refs.Task[]
---@param other wrk-refs.Task[]
---@return wrk-refs.Row[]
function M.rows(here, other)
  local width = 0
  for _, tasks in ipairs({ here, other }) do
    for _, task in ipairs(tasks) do
      width = math.max(width, vim.api.nvim_strwidth(M.ticket(task) or ""))
    end
  end

  local rows = {}
  for group, tasks in ipairs({ here, other }) do
    for _, task in ipairs(tasks) do
      local text = width > 0 and pad(M.ticket(task) or "", width) .. GAP .. task.goal or task.goal
      rows[#rows + 1] = { task = task, text = text, group = group == 1 and "here" or "other" }
    end
  end
  return rows
end

---@class wrk-refs.CriterionRow
---@field criterion wrk-refs.Criterion
---@field number string Its place in the list, right-aligned to the longest.
---@field text string What mini.pick matches and draws: the number, then the body.
---@field mark wrk-refs.Mark Whether it is met.

---The criteria picker's rows, numbered in order.
---@param criteria wrk-refs.Criterion[]
---@return wrk-refs.CriterionRow[]
function M.criteria_rows(criteria)
  local width = #tostring(#criteria)
  local rows = {}
  for i, criterion in ipairs(criteria) do
    local number = (" "):rep(width - #tostring(i)) .. i
    rows[i] = {
      criterion = criterion,
      number = number,
      text = number .. GAP .. criterion.body,
      mark = criterion.met and MET or UNMET,
    }
  end
  return rows
end

---Add one line to `out` from `{ text, group? }` chunks.
---@param out wrk-refs.Lines
---@param chunks [string, string?][]
local function add(out, chunks)
  local row, col, text = #out.lines, 0, {}
  for _, chunk in ipairs(chunks) do
    local s = chunk[1]:gsub("\n", " ")
    if chunk[2] then
      table.insert(out.hls, { row, col, col + #s, chunk[2] })
    end
    text[#text + 1], col = s, col + #s
  end
  table.insert(out.lines, table.concat(text))
end

---Add a blank line, then a section's rule across `width`: its name, then what it counts, muted.
---@param out wrk-refs.Lines
---@param name string
---@param count string?
---@param width integer
local function rule(out, name, count, width)
  local count_text = count and " " .. count or ""
  local dashes = width - vim.api.nvim_strwidth("── " .. name .. count_text .. " ")
  add(out, {})
  add(out, {
    { "── ", "FloatBorder" },
    { name, "MiniPickNormal" },
    { count_text, "Comment" },
    { " " .. ("─"):rep(math.max(dashes, 0)), "FloatBorder" },
  })
end

---@param out wrk-refs.Lines
---@param task wrk-refs.Task
local function header(out, task)
  local mark = M.state(task.state)
  local status = task.state:gsub("_", " ")
  if task.phase ~= "planning" then
    status = status .. DOT .. task.phase:gsub("_", " ")
  end
  local pr = task.pr and task.pr:match("/pull/(%d+)$")
  if pr then
    status = status .. DOT .. "PR #" .. pr
  end
  local ticket = M.ticket(task)

  add(out, { { task.goal, "MiniPickWrkGoal" } })
  add(out, { { mark.icon .. " ", mark.hl }, { status, "Comment" } })
  add(out, { { ticket and ticket .. DOT .. task.id or task.id, "Comment" } })
  if task.repo then
    add(out, { { task.repo:match("[^/]+$") .. (task.branch and DOT .. task.branch or ""), "Comment" } })
  end
  if task.focus then
    add(out, { { "Focus: ", "Comment" }, { task.focus } })
  end
  if task.reason then
    add(out, { { "Reason: ", "Comment" }, { task.reason } })
  end
end

---@param out wrk-refs.Lines
---@param detail wrk-refs.Detail
---@param width integer
local function sections(out, detail, width)
  local criteria = detail.criteria or {}
  if #criteria > 0 then
    local met = #vim.tbl_filter(function(c)
      return c.met
    end, criteria)
    rule(out, "Criteria", ("%d/%d met"):format(met, #criteria), width)
    for _, row in ipairs(M.criteria_rows(criteria)) do
      add(
        out,
        { { GAP .. row.number .. " ", "Comment" }, { row.mark.icon .. " ", row.mark.hl }, { row.criterion.body } }
      )
    end
  end

  local refs = detail.refs or {}
  if #refs > 0 then
    rule(out, "Refs", nil, width)
    local tickets = vim.tbl_map(function(r)
      return M.ticket({ key = r.ref })
    end, refs)
    add(out, { { GAP .. table.concat(tickets, GAP) } })
  end

  local relations = detail.relations or {}
  if #relations > 0 then
    rule(out, "Relations", nil, width)
    for _, r in ipairs(relations) do
      local other = M.ticket({ key = r.other_key }) or r.other
      add(out, { { GAP .. r.kind:gsub("%-", " ") .. GAP, "Comment" }, { other .. GAP .. (r.other_goal or "") } })
    end
  end

  local comments = detail.comments or {}
  if #comments > 0 then
    rule(out, "Comments", nil, width)
    for _, c in ipairs(comments) do
      add(out, { { GAP .. c.kind .. GAP, "Comment" }, { c.body } })
    end
  end
end

---The preview of one task: what `wrk find` gave, then what `wrk show` adds once it answers.
---@param task wrk-refs.Task
---@param detail wrk-refs.Detail? Nil while `wrk show` hasn't answered.
---@param width integer The preview's width, which each section's rule spans.
---@return wrk-refs.Lines
function M.preview(task, detail, width)
  local out = { lines = {}, hls = {} }
  header(out, task)
  if detail and detail.error then
    add(out, {})
    add(out, { { "wrk show: " .. detail.error, "DiagnosticError" } })
  elseif detail then
    sections(out, detail, width)
  end
  return out
end

---The preview of one criterion: whether it is met, its ID, and its whole text.
---@param criterion wrk-refs.Criterion
---@return wrk-refs.Lines
function M.criterion_preview(criterion)
  local out = { lines = {}, hls = {} }
  local mark = criterion.met and MET or UNMET
  add(out, { { mark.icon .. " ", mark.hl }, { criterion.met and "met" or "not met", "Comment" } })
  add(out, { { criterion.id, "Comment" } })
  add(out, {})
  add(out, { { criterion.body } })
  return out
end

---Keybar chunks for a border, keeping only the keys that fit `width`.
---@param keys wrk-refs.KeyLabel[]
---@param width integer
---@return [string, string][]
function M.keybar(keys, width)
  local chunks, used = {}, 0
  for _, k in ipairs(keys) do
    local cells = vim.api.nvim_strwidth(k.key .. " " .. k.label) + 2
    if used + cells > width then
      break
    end
    vim.list_extend(
      chunks,
      { { " " .. k.key .. " ", "MiniPickBorderText" }, { k.label .. " ", "MiniPickKeybarLabel" } }
    )
    used = used + cells
  end
  return chunks
end

return M
