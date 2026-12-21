---Typing `@@` in a markdown buffer opens a picker over wrk's tasks. Its keys
---replace the `@@` with a task's ticket, ticket URL, wrk ID, title, or a
---reference to one of its criteria, and copy the same text to the clipboard.

local modal = require("plugins.wrk-refs.modal")
local view = require("plugins.wrk-refs.view")
local wrk = require("plugins.wrk-refs.wrk")

local M = {}

local NS = vim.api.nvim_create_namespace("wrk-refs")

local CODE = { fenced_code_block = true, indented_code_block = true, code_span = true }

---Where the `@@` that opened the picker sits.
---@class wrk-refs.At
---@field win integer
---@field buf integer
---@field row integer From 0.
---@field col integer The first `@`'s byte, from 0.

---What a picker hands back once it closes.
---@class wrk-refs.Choice
---@field value? wrk-refs.Value Text to put at the `@@`.
---@field criteria? { row: wrk-refs.Row, query: string[], index: integer } A task whose criteria to pick from.

---Whether byte `col` of `row` sits in code: a fenced or indented block, or an inline code span.
---@param buf integer
---@param row integer From 0.
---@param col integer From 0.
---@return boolean
function M._in_code(buf, row, col)
  local parser = vim.treesitter.get_parser(buf, "markdown")
  if not parser then
    return false
  end
  parser:parse({ row, row + 1 })

  local range = { row, col, row, col + 1 }
  local tree = parser:language_for_range(range)
  if tree:lang() ~= "markdown" and tree:lang() ~= "markdown_inline" then
    -- Another language's parser only reads a fenced block's code.
    return true
  end
  local node = tree:named_node_for_range(range)
  while node do
    if CODE[node:type()] then
      return true
    end
    node = node:parent()
  end
  return false
end

---The keys the `@` mapping types: `@`, then the picker when it follows another `@` outside code.
---@return string
function M.at()
  local col = vim.fn.col(".")
  if vim.api.nvim_get_current_line():sub(col - 1, col - 1) ~= "@" or M._in_code(0, vim.fn.line(".") - 1, col - 2) then
    return "@"
  end
  return "@" .. require("helpers.mappings").Cmd("lua require('plugins.wrk-refs').pick()")
end

---Replace the `@@` with `value`, cursor after it, and copy `value` to the clipboard.
---@param at wrk-refs.At
---@param value wrk-refs.Value
local function put(at, value)
  local line = vim.api.nvim_buf_is_valid(at.buf) and vim.api.nvim_buf_get_lines(at.buf, at.row, at.row + 1, false)[1]
  if line and line:sub(at.col + 1, at.col + 2) == "@@" then
    vim.api.nvim_buf_set_text(at.buf, at.row, at.col, at.row, at.col + 2, { value.text })
    if vim.api.nvim_win_is_valid(at.win) and vim.api.nvim_win_get_buf(at.win) == at.buf then
      vim.api.nvim_win_set_cursor(at.win, { at.row + 1, at.col + #value.text })
    end
  end
  require("helpers.paths").copy(value.text, value.label)
end

---@param msg string
---@param level? integer
local function notify(msg, level)
  vim.notify("wrk-refs: " .. msg, level or vim.log.levels.INFO)
end

---Draw `lines` into `buf`, wrapping in the window that shows it.
---@param buf integer
---@param lines fun(width: integer): wrk-refs.Lines
local function draw(buf, lines)
  local win = vim.fn.bufwinid(buf)
  local out = lines(win ~= -1 and vim.api.nvim_win_get_width(win) or 60)
  if win ~= -1 then
    vim.wo[win].wrap, vim.wo[win].linebreak, vim.wo[win].breakindent = true, true, true
  end
  vim.api.nvim_buf_clear_namespace(buf, NS, 0, -1)
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, out.lines)
  for _, hl in ipairs(out.hls) do
    vim.api.nvim_buf_set_extmark(buf, NS, hl[1], hl[2], { end_col = hl[3], hl_group = hl[4] })
  end
end

---Each task's `wrk show`, fetched once in the background as the preview reaches it.
---@param cwd string
---@return fun(task: wrk-refs.Task, on_done?: fun(detail: wrk-refs.Detail)): wrk-refs.Detail?
local function details(cwd)
  ---@type table<string, wrk-refs.Detail|false>
  local cache = {}
  ---@type table<string, fun(detail: wrk-refs.Detail)[]>
  local waiting = {}
  return function(task, on_done)
    local detail = cache[task.id]
    if detail then
      return detail
    end
    if on_done then
      waiting[task.id] = waiting[task.id] or {}
      table.insert(waiting[task.id], on_done)
    end
    if detail == nil then
      cache[task.id] = false
      wrk.show(task.id, cwd, function(d)
        cache[task.id] = d
        for _, fn in ipairs(waiting[task.id] or {}) do
          fn(d)
        end
        waiting[task.id] = nil
      end)
    end
  end
end

---Draw the state icon before each row with the current row's band, as mini.pick's rows have.
---@generic T
---@param buf integer
---@param rows T[] The rows shown, in order.
---@param mark fun(row: T): wrk-refs.Mark, boolean The row's mark, and whether it is current.
local function marks(buf, rows, mark)
  for i, row in ipairs(rows) do
    local m, current = mark(row)
    vim.api.nvim_buf_set_extmark(buf, NS, i - 1, 0, {
      virt_text = { { " " .. m.icon .. " ", current and { m.hl, "MiniPickMatchCurrent" } or m.hl } },
      virt_text_pos = "inline",
      priority = 199,
    })
  end
end

---`source.show` for the tasks: state icons, other repos' names, and a rule above the first of them.
---@param buf integer
---@param rows wrk-refs.Row[]
---@param query string[]
local function show_tasks(buf, rows, query)
  MiniPick.default_show(buf, rows, query)
  vim.api.nvim_buf_clear_namespace(buf, NS, 0, -1)
  local matches = MiniPick.get_picker_matches() or {}
  marks(buf, rows, function(row)
    return view.state(row.task.state), row == matches.current
  end)

  local first_other = vim.iter(matches.all or {}):find(function(row)
    return row.group == "other"
  end)
  local state = MiniPick.get_picker_state()
  local width = state and vim.api.nvim_win_get_width(state.windows.main) or 80
  for i, row in ipairs(rows) do
    if row.group == "other" and row.task.repo then
      vim.api.nvim_buf_set_extmark(buf, NS, i - 1, 0, {
        virt_text = { { " " .. row.task.repo:match("[^/]+$") .. " ", "Comment" } },
        virt_text_pos = "right_align",
        priority = 199,
      })
    end
    if row == first_other then
      vim.api.nvim_buf_set_extmark(buf, NS, i - 1, 0, {
        virt_lines = {
          {
            { "── ", "FloatBorder" },
            { "Other repos", "MiniPickNormal" },
            { " " .. ("─"):rep(math.max(width - 15, 0)), "FloatBorder" },
          },
        },
        virt_lines_above = true,
        priority = 199,
      })
    end
  end
  if state then
    require("plugins.mini-pickers.render").reserve_trail_row(state.windows.main, rows[1] == first_other)
  end
end

---`source.match`: mini.pick's fuzzy match, keeping this repo's tasks above the rest.
---@param here_count integer How many of the items, from the first, are this repo's.
---@return fun(stritems: string[], inds: integer[], query: string[]): integer[]
local function match(here_count)
  return function(stritems, inds, query)
    local matched = MiniPick.default_match(stritems, inds, query, { sync = true }) or {}
    local here, other = {}, {}
    for _, i in ipairs(matched) do
      table.insert(i <= here_count and here or other, i)
    end
    return vim.list_extend(here, other)
  end
end

---Pick a task, then what of it to put at the `@@`.
---@param rows wrk-refs.Row[]
---@param here_count integer
---@param detail fun(task: wrk-refs.Task, on_done?: fun(detail: wrk-refs.Detail)): wrk-refs.Detail?
---@param resume { query?: string[], current?: integer, mode?: "insert"|"normal" }
---@return wrk-refs.Choice?
local function pick_task(rows, here_count, detail, resume)
  local choice

  ---@param key string
  ---@return fun(row: wrk-refs.Row): boolean?
  local function value(key)
    return function(row)
      local v = view.values(row.task)[key]
      if not v then
        notify(("%s has no ticket URL"):format(view.ticket(row.task) or "this task"), vim.log.levels.WARN)
        return
      end
      choice = { value = v }
      return true
    end
  end

  ---@param row wrk-refs.Row
  local function criteria(row)
    local d = detail(row.task)
    if d and not d.error and #(d.criteria or {}) == 0 then
      notify(("%s has no criteria"):format(view.ticket(row.task) or "this task"), vim.log.levels.WARN)
      return
    end
    local matches = assert(MiniPick.get_picker_matches())
    choice = { criteria = { row = row, query = MiniPick.get_picker_query() or {}, index = matches.current_ind } }
    return true
  end

  modal.start({
    source = {
      name = "wrk tasks",
      items = rows,
      match = match(here_count),
      show = show_tasks,
      preview = function(buf, row)
        local function fill(d)
          draw(buf, function(width)
            return view.preview(row.task, d, width)
          end)
        end
        fill(detail(row.task, function(d)
          if vim.api.nvim_buf_is_valid(buf) then
            fill(d)
            vim.cmd.redraw()
          end
        end))
      end,
    },
    actions = {
      { key = "<CR>", label = "ticket", run = value("<CR>") },
      { key = "t", label = "title", run = value("t") },
      { key = "w", label = "wrk ID", run = value("w") },
      { key = "u", label = "URL", run = value("u") },
      { key = "m", label = "link", run = value("m") },
      { key = "c", label = "criteria", run = criteria },
    },
    query = resume.query,
    current = resume.current,
    mode = resume.mode,
  })
  return choice
end

---Pick one of `task`'s criteria, and whether to put its reference or its text at the `@@`.
---@param task wrk-refs.Task
---@param detail fun(task: wrk-refs.Task, on_done?: fun(detail: wrk-refs.Detail)): wrk-refs.Detail?
---@return wrk-refs.Value?
local function pick_criterion(task, detail)
  local d = detail(task)
  if not d and not vim.wait(10000, function()
    d = detail(task)
    return d ~= nil
  end) then
    notify("wrk show timed out", vim.log.levels.ERROR)
    return
  end
  ---@cast d -nil
  if d.error then
    notify(d.error, vim.log.levels.ERROR)
    return
  end

  local rows = view.criteria_rows(d.criteria or {})
  local choice
  modal.start({
    source = {
      name = (view.ticket(task) or "task") .. " criteria",
      items = rows,
      show = function(buf, shown, query)
        MiniPick.default_show(buf, shown, query)
        vim.api.nvim_buf_clear_namespace(buf, NS, 0, -1)
        local current = (MiniPick.get_picker_matches() or {}).current
        marks(buf, shown, function(row)
          return row.mark, row == current
        end)
      end,
      preview = function(buf, row)
        draw(buf, function()
          return view.criterion_preview(row.criterion)
        end)
      end,
    },
    actions = {
      {
        key = "<CR>",
        label = "reference",
        run = function(row)
          choice = { text = view.criterion_ref(task, row.criterion), label = "criterion reference" }
          return true
        end,
      },
      {
        key = "t",
        label = "text",
        run = function(row)
          choice = { text = row.criterion.body, label = "criterion text" }
          return true
        end,
      },
    },
  })
  return choice
end

---Open the task picker for the `@@` before the cursor, and put what it picks there.
function M.pick()
  local win = vim.api.nvim_get_current_win()
  local cursor = vim.api.nvim_win_get_cursor(win)
  ---@type wrk-refs.At
  local at = { win = win, buf = vim.api.nvim_win_get_buf(win), row = cursor[1] - 1, col = cursor[2] - 2 }
  if package.loaded["blink.cmp"] then
    require("blink.cmp").hide()
  end

  local cwd = vim.fn.getcwd()
  local tasks, err = wrk.find(cwd)
  if not tasks then
    notify(err or "wrk find failed", vim.log.levels.ERROR)
    return
  end
  local rows = view.rows(tasks.here, tasks.other)
  if #rows == 0 then
    notify("wrk has no tasks yet")
    return
  end

  local detail = details(cwd)
  local resume = {}
  while true do
    local choice = pick_task(rows, #tasks.here, detail, resume)
    if choice and choice.value then
      return put(at, choice.value)
    end
    local criteria = choice and choice.criteria
    if not criteria then
      return
    end

    local value = pick_criterion(criteria.row.task, detail)
    if value then
      return put(at, value)
    end
    resume = { query = criteria.query, current = criteria.index, mode = "normal" }
  end
end

return M
