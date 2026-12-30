local root = vim.fn.fnamemodify(assert(debug.getinfo(1, "S")).source:sub(2), ":p:h:h:h")

-- Runs inside the booted Neovim once the scheduled and deferred plugin setup has had
-- a moment to run, then writes what it saw to the path substituted for %q.
local collector = [[
vim.defer_fn(function()
  local notices = {}
  for _, notice in pairs(MiniNotify and MiniNotify.get_all() or {}) do
    if notice.level == "ERROR" or notice.level == "WARN" then
      table.insert(notices, notice.level .. " " .. notice.msg)
    end
  end
  local messages = vim.api.nvim_exec2("messages", { output = true }).output
  vim.fn.writefile({ vim.json.encode({ messages = messages, notices = notices }) }, %q)
  vim.cmd("qa!")
end, 1500)
]]

---A collector that reports what `expr`, a Lua expression, evaluates to in the booted
---Neovim, as the report's `value`.
---@param expr string
---@return string
local function reporting(expr)
  return ([[
vim.defer_fn(function()
  vim.fn.writefile({ vim.json.encode({ value = %s }) }, %%q)
  vim.cmd("qa!")
end, 1500)
]]):format(expr)
end

---Boot this checkout's whole config headless, editing a Lua file so the plugins
---that load on FileType run too. Its palette file is `dir`'s `palette.json`.
---@param dir string Scratch directory, also the booted Neovim's cwd.
---@param probe? string Collector to run instead of the default; `%q` is the report path.
---@param args? string[] Startup arguments, run before the collector.
---@param stdin? string Text piped in and read as the buffer, in place of the Lua file.
---@return table report
local function boot(dir, probe, args, stdin)
  local report = dir .. "/report.json"
  vim.fn.writefile(vim.split((probe or collector):format(report), "\n"), dir .. "/collect.lua")
  local config = vim.fn.stdpath("config")
  local rtp = ("lua vim.opt.rtp:remove({ %q, %q }); vim.opt.rtp:prepend(%q); vim.opt.rtp:append(%q)"):format(
    config,
    config .. "/after",
    root,
    root .. "/after"
  )
  -- minimal_init moved XDG_STATE_HOME to a temp dir, where mise's shims would find
  -- no trust record and refuse to run the tools the config starts.
  local env = vim.fn.environ()
  env.XDG_STATE_HOME = nil

  local cmd = {
    vim.v.progpath,
    "--headless",
    "-i",
    "NONE",
    "-n",
    "--cmd",
    rtp,
    "--cmd",
    ("lua require('helpers.palette').PATH = %q"):format(dir .. "/palette.json"),
    "-u",
    root .. "/init.lua",
  }
  vim.list_extend(cmd, args or {})
  vim.list_extend(cmd, { "-c", "luafile " .. dir .. "/collect.lua", stdin and "-" or dir .. "/probe.lua" })

  local result = vim.system(cmd, { cwd = dir, env = env, clear_env = true, text = true, stdin = stdin }):wait(30000)
  assert.equal(0, result.code, result.stderr)

  local seen = vim.json.decode(table.concat(vim.fn.readfile(report), "\n"))
  seen.stderr = result.stderr
  return seen
end

-- Pairs each highlight attribute the config paints with the palette role it should
-- carry (or a colour per background, where a variant leaves the palette), as startup
-- leaves it and under both backgrounds, so a palette retune or a scheme swap cannot
-- drift them apart. The synthetic palette sits in the booted
-- Neovim's cwd.
local palette_probe = [[
vim.defer_fn(function()
  local function hex(n) return type(n) == "number" and ("#%%06x"):format(n) or tostring(n or "none") end
  local variants = vim.json.decode(table.concat(vim.fn.readfile(vim.fn.getcwd() .. "/palette.json"), "\n"))
  local checks = {
    { "MiniPickMatchCurrent", "bg", "sel0" },
    { "MiniPickMatchRanges", "fg", "cyan.base" },
    { "LinkHover", "bg", "sel0" },
    { "LinkHoverIcon", "fg", "cyan.base" },
    { "FlashYank", "bg", "green.base" },
    { "FlashPaste", "bg", "purple.base" },
    { "ModesInsertCursor", "bg", "green.base" },
    { "ModesReplaceCursor", "bg", "orange.base" },
    { "ModesVisualCursor", "bg", "pink.base" },
    { "MiniStatuslineModeVisual", "fg", "bg1" },
    { "MiniStatuslineModeVisual", "bg", "pink.base" },
    { "ModesVisualVisual", "bg", "sel0" },
    { "LineNr", "fg", "fg3" },
    { "FoldColumn", "fg", "fg3" },
    { "NonText", "fg", "bg4" },
    { "WinSeparator", "fg", "bg4" },
    { "FloatBorder", "fg", "bg4" },
    { "StatusLine", "bg", "bg0" },
    { "MiniStatuslineFilename", "bg", "bg0" },
    { "MiniStatuslinePill", "fg", "fg1" },
    { "MiniStatuslinePill", "bg", "bg2" },
    { "MiniStatuslinePillCap", "fg", "bg2" },
    { "MiniStatuslinePillCap", "bg", "bg0" },
    { "MiniStatuslinePillIconAzure", "bg", "bg2" },
    { "Search", "bg", "sel1" },
    { "DiffAdd", "bg", "diff.add" },
    { "DiffText", "bg", "diff.text" },
    { "GitSignsAdd", "fg", "green.base" },
    { "@markup.heading", "fg", "purple.base" },
    { "@markup.heading", "bold", true },
    { "@markup.strong", "fg", "orange.base" },
    { "@markup.strong", "bold", true },
    { "@markup.italic", "fg", "yellow.base" },
    { "@markup.italic", "italic", true },
    { "@markup.raw", "fg", "green.base" },
    { "@markup.link.label", "fg", "pink.base" },
    { "@markup.link.url", "fg", "cyan.base" },
    { "@markup.list", "fg", "cyan.base" },
    { "RenderMarkdownBullet", "fg", "cyan.base" },
    { "String", "fg", { dark = "yellow.base", light = "#007d77" } },
    { "@string", "fg", { dark = "yellow.base", light = "#007d77" } },
    { "Character", "fg", { dark = "yellow.base", light = "#007d77" } },
    { "@character", "fg", { dark = "yellow.base", light = "#007d77" } },
    { "@string.regexp", "fg", "red.base" },
    { "@string.regex", "fg", "red.base" },
    { "@exception", "fg", "pink.base" },
    { "@lsp.type.namespace", "fg", "pink.base" },
    { "@lsp.type.typeParameter", "fg", "cyan.base" },
    { "@lsp.type.typeParameter", "italic", true },
    { "BlinkCmpLabelMatch", "fg", "cyan.base" },
    { "BlinkCmpMenuBorder", "fg", "bg4" },
    { "BlinkCmpDocBorder", "fg", "bg4" },
    { "BlinkCmpSignatureHelpBorder", "fg", "bg4" },
    { "ColorColumn", "bg", "bg2" },
    { "Folded", "bg", "bg2" },
    { "TabLine", "bg", "bg2" },
    { "TabLineFill", "bg", "bg1" },
    { "PmenuThumb", "bg", "bg4" },
    { "RenderMarkdownDash", "fg", "comment" },
    { "Added", "fg", "green.base" },
    { "Removed", "fg", "red.base" },
    { "@property.json", "fg", "cyan.base" },
    { "@keyword.json5", "fg", "cyan.base" },
    { "@property.yaml", "fg", "cyan.base" },
    { "@property.toml", "fg", "cyan.base" },
    { "@property.git_config", "fg", "cyan.base" },
    { "@property.kdl", "fg", "cyan.base" },
    { "@string.special.url", "fg", "cyan.base" },
    { "@string.special.url", "underline", true },
    { "@function.macro", "fg", "green.base" },
    { "@lsp.type.macro", "fg", "green.base" },
  }
  ---A parsed scratch buffer in `filetype`.
  local function parsed(filetype, lines)
    local buf = vim.api.nvim_create_buf(false, true)
    vim.api.nvim_buf_set_lines(buf, 0, -1, true, lines)
    vim.bo[buf].filetype = filetype
    vim.treesitter.get_parser(buf):parse(true)
    return buf
  end
  local diff = parsed("diff", { "--- a/f.lua", "+++ b/f.lua", "@@ -1 +1 @@", "-a = 1", "+a = 2" })
  local json = parsed("json", { '{ "key": 1 }' })
  local toml = parsed("toml", { '"quoted key" = 1' })
  -- A character as treesitter draws it.
  local drawn_checks = {
    { "diff ---", diff, 0, 0, "fg", "fg0" },
    { "diff ---", diff, 0, 0, "bold", true },
    { "diff +++", diff, 1, 0, "fg", "fg0" },
    { "diff +++", diff, 1, 0, "bold", true },
    { "diff @@", diff, 2, 0, "fg", "cyan.base" },
    { "diff @@", diff, 2, 0, "italic", true },
    { "diff -", diff, 3, 0, "fg", "red.base" },
    { "diff +", diff, 4, 0, "fg", "green.base" },
    { "json key", json, 0, 3, "fg", "cyan.base" },
    { "toml quoted key", toml, 0, 0, "fg", "cyan.base" },
  }
  -- The highest-priority capture at a position, which draws over the others.
  local function drawn(buf, row, col)
    local top, name
    for _, capture in ipairs(vim.treesitter.get_captures(buf, { row, col })) do
      local priority = tonumber(capture.metadata.priority) or vim.hl.priorities.treesitter
      if not top or priority >= top then
        top, name = priority, "@" .. capture.capture .. "." .. capture.lang
      end
    end
    return vim.api.nvim_get_hl(0, { name = name, link = false })
  end

  local pairs_seen = { { "scheme at startup", tostring(vim.g.colors_name), "dracula-pro" } }
  local function expect(label, got, want, bg)
    if type(want) == "table" then
      want = want[bg]
    end
    if type(want) == "string" and not vim.startswith(want, "#") then
      want = vim.tbl_get(variants[bg], unpack(vim.split(want, ".", { plain = true })))
    end
    table.insert(pairs_seen, { label, hex(got), tostring(want):lower() })
  end
  local function check_all(label, bg)
    for _, check in ipairs(checks) do
      local group, attr, want = unpack(check)
      expect(label .. " " .. group .. "." .. attr, vim.api.nvim_get_hl(0, { name = group, link = false })[attr], want, bg)
    end
    for _, check in ipairs(drawn_checks) do
      local what, buf, row, col, attr, want = unpack(check)
      expect(label .. " " .. what .. " " .. attr, drawn(buf, row, col)[attr], want, bg)
    end
  end

  check_all("startup " .. vim.o.background, vim.o.background)
  for _, bg in ipairs({ "dark", "light" }) do
    vim.o.background = bg
    vim.cmd.colorscheme("dracula-pro")
    check_all(bg, bg)
  end
  local heading_bgs = require("render-markdown.state").get(0).heading.backgrounds
  table.insert(pairs_seen, { "render-markdown heading backgrounds", vim.inspect(heading_bgs), "{}" })
  vim.fn.writefile({ vim.json.encode({ pairs = pairs_seen }) }, %q)
  vim.cmd("qa!")
end, 1500)
]]

-- Whether dap-view's panel, opened the way dap-view opens it, survives :only.
local dap_view_probe = reporting([[
(function()
  require("helpers.dap").load()
  local buf = vim.api.nvim_create_buf(false, true)
  local win = vim.api.nvim_open_win(buf, false, { split = "below" })
  vim.bo[buf].filetype = "dap-view"
  vim.cmd("only")
  return vim.api.nvim_win_is_valid(win)
end)()
]])

-- Whether a dap-view console survives :only when swapped into a window already open.
local dap_console_probe = reporting([[
(function()
  require("helpers.dap").load()
  local console = vim.api.nvim_create_buf(false, true)
  vim.bo[console].filetype = "dap-view-term"
  local win = vim.api.nvim_open_win(vim.api.nvim_create_buf(false, true), false, { split = "below" })
  vim.api.nvim_win_set_buf(win, console)
  vim.cmd("only")
  return vim.api.nvim_win_is_valid(win)
end)()
]])

-- 'scrolloffpad' in a file's window, a help page's, a float's, and a scratch split's.
local scrolloffpad_probe = reporting([[
(function()
  local pads = { file = vim.wo.scrolloffpad }
  vim.cmd("help help")
  pads.help = vim.wo.scrolloffpad
  vim.api.nvim_open_win(vim.api.nvim_get_current_buf(), true, { relative = "editor", row = 1, col = 1, width = 20, height = 5 })
  pads.float = vim.wo.scrolloffpad
  vim.cmd("close")
  vim.api.nvim_open_win(vim.api.nvim_create_buf(false, true), true, { split = "below" })
  pads.scratch = vim.wo.scrolloffpad
  return pads
end)()
]])

-- Whether each yank, paste and link-hover feedback group draws a background.
local feedback_probe = reporting([[
vim.iter({ "FlashYank", "FlashPaste", "LinkHover", "LinkHoverIcon" }):fold({}, function(drawn, group)
  drawn[group] = vim.api.nvim_get_hl(0, { name = group, link = false }).bg ~= nil
  return drawn
end)
]])

-- Edits a file in `worktree`, then moves it to `trash` the way `wt remove` does
-- (deleting it too when asked), and runs the quit-time autocmds with mini.sessions
-- pointed at `sessions`, reporting the sessions they wrote and any error they raised.
---@param worktree string
---@param trash string
---@param sessions string
---@param delete boolean
---@return string
local function leave_probe(worktree, trash, sessions, delete)
  return ([[
vim.defer_fn(function()
  MiniSessions.config.directory = %q
  vim.fn.chdir(%q)
  vim.cmd.edit("a.lua")
  vim.fn.rename(%q, %q)
  if %s then
    vim.fn.delete(%q, "rf")
  end
  vim.v.errmsg = ""
  local ok, err = pcall(vim.api.nvim_exec_autocmds, "VimLeavePre", {})
  local report = { written = vim.fn.readdir(MiniSessions.config.directory), err = ok and vim.v.errmsg or tostring(err) }
  vim.fn.writefile({ vim.json.encode({ value = report }) }, %%q)
  vim.cmd("qa!")
end, 1500)
]]):format(sessions, worktree, worktree, trash, tostring(delete), trash)
end

-- Types <Tab> and <CR> into a picker over a, b and c in one input, and reports the
-- item the picker returns.
local tab_enter_probe = [[
vim.defer_fn(function()
  vim.defer_fn(function() vim.api.nvim_input("<Tab><CR>") end, 100)
  local chosen = MiniPick.start({ source = { items = { "a", "b", "c" }, choose = function() end } })
  vim.fn.writefile({ vim.json.encode({ value = chosen }) }, %q)
  vim.cmd("qa!")
end, 1500)
]]

---A collector that edits note.md, types `inputs` 100ms apart so work a mapping
---schedules lands before the next input, and reports the buffer's lines.
---@param inputs string[]
---@return string
local function typing(inputs)
  return ([[
vim.defer_fn(function()
  vim.cmd.edit("note.md")
  local inputs = %s
  local function step(i)
    if i > #inputs then
      vim.fn.writefile({ vim.json.encode({ value = vim.api.nvim_buf_get_lines(0, 0, -1, false) }) }, %%q)
      vim.cmd("qa!")
      return
    end
    vim.api.nvim_input(inputs[i])
    vim.defer_fn(function() step(i + 1) end, 100)
  end
  step(1)
end, 1500)
]]):format(vim.inspect(inputs))
end

-- Opens the winbar's last segment over a/b/c.lua, then reports after each key the
-- open menu's depth and the row its cursor is on, or "editor" once every menu is shut.
local dropbar_probe = [[
vim.defer_fn(function()
  local function where()
    local menu = require("dropbar.utils").menu.get_current()
    if not menu then
      return next(_G.dropbar.menus) and "a menu left open" or "editor"
    end
    local depth = 0
    for _ in function(_, m) return m.prev_menu end, nil, menu do depth = depth + 1 end
    local row = vim.api.nvim_win_get_cursor(menu.win)[1]
    return depth .. ":" .. vim.trim(menu.entries[row].components[2].name)
  end
  vim.api.nvim_eval_statusline(vim.wo.winbar, { winid = 0, use_winbar = true })
  vim.fn.maparg(" bb", "n", false, true).callback()
  local seen = { where() }
  for _, key in ipairs({ "l", "h", "h", "h", "l", "h", "l", "<Esc>" }) do
    vim.api.nvim_feedkeys(vim.keycode(key), "mx", false)
    table.insert(seen, where())
  end
  vim.fn.writefile({ vim.json.encode({ value = seen }) }, %q)
  vim.cmd("qa!")
end, 1500)
]]

-- Opens the winbar's last segment over a/b/c.lua and reports the winbar the file's
-- window renders while that menu is open.
local dropbar_winbar_probe = [[
vim.defer_fn(function()
  local win = vim.api.nvim_get_current_win()
  vim.api.nvim_eval_statusline(vim.wo.winbar, { winid = win, use_winbar = true })
  vim.fn.maparg(" bb", "n", false, true).callback()
  local winbar = vim.api.nvim_eval_statusline(vim.wo[win].winbar, { winid = win, use_winbar = true }).str
  vim.fn.writefile({ vim.json.encode({ value = winbar }) }, %q)
  vim.cmd("qa!")
end, 1500)
]]

-- Opens the winbar's last segment over a/b/c.lua and reports the first line of each
-- float titled c.lua, then how many of those outlive <Esc>.
local dropbar_preview_probe = [[
vim.defer_fn(function()
  local function opened()
    return vim.tbl_filter(function(win)
      local title = vim.api.nvim_win_get_config(win).title
      return title ~= nil and vim.trim(title[1][1]) == "c.lua"
    end, vim.api.nvim_list_wins())
  end
  vim.api.nvim_eval_statusline(vim.wo.winbar, { winid = 0, use_winbar = true })
  vim.fn.maparg(" bb", "n", false, true).callback()
  local shown = vim.tbl_map(function(win)
    return vim.api.nvim_buf_get_lines(vim.api.nvim_win_get_buf(win), 0, 1, false)[1]
  end, opened())
  vim.api.nvim_feedkeys(vim.keycode("<Esc>"), "mx", false)
  vim.wait(500, function() return #opened() == 0 end)
  vim.fn.writefile({ vim.json.encode({ value = { shown = shown, left = #opened() } }) }, %q)
  vim.cmd("qa!")
end, 1500)
]]

---A collector that runs `prepare`, then types each step's keys and reports, as a list,
---what the step's Lua expression evaluates to 300ms later.
---@param prepare string
---@param steps { keys: string, see: string }[]
---@return string
local function stepping(prepare, steps)
  local list = vim.tbl_map(function(step)
    return ("{ %q, function() return %s end }"):format(step.keys, step.see)
  end, steps)
  return ([[
vim.defer_fn(function()
  %s
  local steps, seen = { %s }, {}
  local function step(i)
    if not steps[i] then
      vim.fn.writefile({ vim.json.encode({ value = seen }) }, %%q)
      return vim.cmd("qa!")
    end
    vim.api.nvim_input(steps[i][1])
    vim.defer_fn(function()
      seen[i] = steps[i][2]()
      step(i + 1)
    end, 300)
  end
  step(1)
end, 1500)
]]):format(prepare, table.concat(list, ", "))
end

-- Opens the outline from the left of two splits, focuses it again from the code, then
-- closes it from inside.
local outline_toggle_probe = stepping(
  [[
  vim.cmd("vsplit | wincmd h")
  local code = vim.api.nvim_get_current_win()
  local function seen()
    local columns = vim.tbl_map(function(leaf)
      return vim.bo[vim.api.nvim_win_get_buf(leaf[2])].filetype
    end, vim.fn.winlayout()[2])
    return { columns = columns, focused = vim.bo.filetype, in_code = vim.api.nvim_get_current_win() == code }
  end
]],
  {
    { keys = "<Space>jo", see = "seen()" },
    { keys = "<C-w>p", see = "seen()" },
    { keys = "<Space>jo", see = "seen()" },
    { keys = "<Space>jo", see = "seen()" },
  }
)

-- The symbol on the outline's selected row as the cursor moves through nested.lua.
local outline_follow_probe = stepping(
  [[
  local function selected()
    for _, win in ipairs(vim.api.nvim_list_wins()) do
      local buf = vim.api.nvim_win_get_buf(win)
      if vim.bo[buf].filetype == "aerial" then
        local row = vim.api.nvim_win_get_cursor(win)[1]
        return vim.fn.matchstr(vim.api.nvim_buf_get_lines(buf, row - 1, row, true)[1], "[A-Za-z.]*$")
      end
    end
  end
]],
  {
    { keys = "5G<Space>jo", see = "selected()" },
    { keys = "<C-w>p8G", see = "selected()" },
    { keys = "11G", see = "selected()" },
    { keys = "4G0", see = "selected()" },
  }
)

-- The line the code's cursor is on in nested.lua, as the outline takes focus, moves
-- between rows, and closes, and then a jump back.
local outline_reveal_probe = stepping(
  [[
  local code = vim.api.nvim_get_current_win()
  local function seen()
    return { line = vim.api.nvim_win_get_cursor(code)[1], in_outline = vim.bo.filetype == "aerial" }
  end
]],
  {
    { keys = "8G<Space>jo", see = "seen()" },
    { keys = "j", see = "seen()" },
    { keys = "k", see = "seen()" },
    { keys = "j", see = "seen()" },
    { keys = "<Space>jo", see = "seen()" },
    { keys = "<C-o>", see = "seen()" },
  }
)

-- What the tabline and statusline name while the outline has focus.
local outline_names_probe = stepping([[vim.cmd("tab split")]], {
  {
    keys = "<Space>jo",
    see = [[{
      focused = vim.bo.filetype,
      tabline = vim.api.nvim_eval_statusline(vim.o.tabline, { use_tabline = true }).str,
      statusline = vim.api.nvim_eval_statusline(vim.o.statusline, {}).str,
    }]],
  },
})

-- The outline's text, trimmed, for a file that has no symbols.
local outline_empty_probe = stepping("", {
  { keys = "<Space>jo", see = [[vim.trim(table.concat(vim.api.nvim_buf_get_lines(0, 0, -1, true), "\n"))]] },
})

---A collector that opens the symbol outline in two tabs, writes a session to `sessions`
---as quitting does, and reports how many windows reading it back leaves in each tab.
---@param sessions string
---@return string
local function outline_session_probe(sessions)
  return ([[
vim.defer_fn(function()
  MiniSessions.config.directory = %q
  -- Outside the temp directories, whose buffers never reach a session.
  vim.cmd.edit(%q)
  require("helpers.outline").toggle()
  vim.cmd("wincmd p | tab split")
  require("helpers.outline").toggle()
  local function count()
    return vim.tbl_map(function(tab)
      return #vim.tbl_filter(function(win)
        return vim.api.nvim_win_get_config(win).relative == ""
      end, vim.api.nvim_tabpage_list_wins(tab))
    end, vim.api.nvim_list_tabpages())
  end
  local report = { opened = count() }
  MiniSessions.write("outline", { verbose = false })
  MiniSessions.read("outline", { force = true, verbose = false })
  report.restored = count()
  vim.fn.writefile({ vim.json.encode({ value = report }) }, %%q)
  vim.cmd("qa!")
end, 1500)
]]):format(sessions, root .. "/init.lua")
end

describe("startup", function()
  ---@type string
  local dir

  before_each(function()
    -- A temp cwd is also one mini.sessions never writes a session for.
    dir = vim.fn.tempname()
    vim.fn.mkdir(dir, "p")
  end)

  after_each(function()
    vim.fn.delete(dir, "rf")
  end)

  it("loads the whole config without an error or warning", function()
    local seen = boot(dir)

    assert.equal("", seen.stderr)
    assert.equal("", seen.messages)
    assert.same({}, seen.notices)
  end)

  it("keeps a colorscheme chosen on the command line", function()
    local seen = boot(dir, reporting("vim.g.colors_name"), { "-c", "colorscheme default" })

    assert.equal("default", seen.value)
  end)

  it("keeps files unmodifiable under -M, but not the buffers plugins draw in", function()
    local probe = "{ file = vim.bo.modifiable, scratch = vim.bo[vim.api.nvim_create_buf(false, true)].modifiable }"
    local seen = boot(dir, reporting(probe), { "-M" })

    assert.same({ file = false, scratch = true }, seen.value)
  end)

  it("marks added and changed lines with different git signs, staged or not", function()
    local signs = [[vim.tbl_map(function(signs)
      return { signs.add.text, signs.change.text }
    end, { require("gitsigns.config").config.signs, require("gitsigns.config").config.signs_staged })]]
    local seen = boot(dir, reporting(signs))

    for _, pair in ipairs(seen.value) do
      assert.are_not.equal(pair[1], pair[2])
    end
  end)

  it("centers its tabs, each 25 cells wide with a cell between", function()
    local tabline = "vim.api.nvim_eval_statusline(vim.o.tabline, { use_tabline = true }).str"
    local seen = boot(dir, reporting(tabline), { "-c", "tabnew" })

    local left, tabs, right = seen.value:match("^( *)(.-)( *)$")
    assert.equal(25 + 1 + 25, vim.api.nvim_strwidth(tabs))
    assert.is_true(math.abs(#left - #right) <= 1)
  end)

  it("centers a file's icon and path from its repo root in the statusline, on a rounded pill", function()
    -- tempname()'s basename is a bare counter, which a digit in the line could match.
    local repo = dir .. "/pill-repo"
    vim.fn.mkdir(repo .. "/.git", "p")
    require("support.palette").write(repo)
    local line = "vim.api.nvim_eval_statusline(vim.o.statusline, {}).str"
    local icon = "(MiniIcons.get('file', vim.api.nvim_buf_get_name(0)))"
    ---@type { line: string, icon: string }
    local seen = boot(repo, reporting(("{ line = %s, icon = %s }"):format(line, icon))).value

    assert.is_nil(seen.line:find(vim.fs.basename(repo), 1, true))
    local left_cap, right_cap = vim.fn.nr2char(0xE0B6), vim.fn.nr2char(0xE0B4)
    local pill = left_cap .. " " .. seen.icon .. " probe%.lua " .. right_cap
    local left, right = seen.line:match("^(.*)" .. pill .. "(.*)$")
    assert(left and right, seen.line)
    assert.is_true(math.abs(vim.api.nvim_strwidth(left) - vim.api.nvim_strwidth(right)) <= 1)
  end)

  it("shrinks its tabs to fill a line too narrow for them", function()
    local tabline = "vim.api.nvim_eval_statusline(vim.o.tabline, { use_tabline = true }).str"
    local seen = boot(dir, reporting(tabline), { "-c", "set columns=59", "-c", "tabnew", "-c", "tabnew" })

    local tabs = vim.trim(seen.value)
    assert.is_false(vim.startswith(tabs, "<"))
    assert.is_true(vim.api.nvim_strwidth(tabs) <= 59)
    assert.is_true(vim.api.nvim_strwidth(tabs) > 59 - 3)
  end)

  it("grows a tab to fit its name, up to 70 cells", function()
    local tabline = "vim.api.nvim_eval_statusline(vim.o.tabline, { use_tabline = true }).str"
    local forty, ninety = ("a"):rep(36) .. ".lua", ("b"):rep(86) .. ".lua"
    local args = { "-c", "set columns=200", "-c", "tabnew " .. forty, "-c", "tabnew " .. ninety }
    local seen = boot(dir, reporting(tabline), args)

    -- probe.lua's tab stays 25; the 40-cell name's takes 48 with its icons, padding and ends.
    assert.equal(25 + 1 + 48 + 1 + 70, vim.api.nvim_strwidth(vim.trim(seen.value)))
  end)

  it("cuts only a tab too long for the room the shorter tabs leave", function()
    local tabline = "vim.api.nvim_eval_statusline(vim.o.tabline, { use_tabline = true }).str"
    local seen = boot(dir, reporting(tabline), { "-c", "tabnew " .. ("b"):rep(86) .. ".lua" })

    assert.equal(25 + 1 + 54, vim.api.nvim_strwidth(vim.trim(seen.value)))
  end)

  it("drops a tab's rounded ends when its colors have no background", function()
    local tabline = "vim.api.nvim_eval_statusline(vim.o.tabline, { use_tabline = true }).str"
    local seen = boot(dir, reporting(tabline), { "-c", "colorscheme default", "-c", "hi TabLineSel guibg=NONE" })

    assert.is_nil(seen.value:find(vim.fn.nr2char(0xE0B6), 1, true))
    assert.is_nil(seen.value:find(vim.fn.nr2char(0xE0B4), 1, true))
  end)

  it("moves a picker's selection with <Tab> before a <CR> typed with it", function()
    assert.equal("b", boot(dir, tab_enter_probe).value)
  end)

  it("opens an empty line between a markdown code fence's backticks on <CR>", function()
    local seen = boot(dir, typing({ "i```", "<CR>", "lua<Esc>" }))

    assert.same({ "```", "lua", "```" }, seen.value)
  end)

  it("continues a markdown list item on <CR>", function()
    local seen = boot(dir, typing({ "i- a", "<CR>", "b<Esc>" }))

    assert.same({ "- a", "- b" }, seen.value)
  end)

  describe("breadcrumb menus over a/b/c.lua", function()
    before_each(function()
      vim.fn.mkdir(dir .. "/a/b", "p")
      -- Only a comment, so no code symbol follows the file in the winbar.
      vim.fn.writefile({ "-- c" }, dir .. "/a/b/c.lua")
    end)

    it("walk like a bar: l descends, h steps out, <Esc> leaves", function()
      local seen = boot(dir, dropbar_probe, { "-c", "edit a/b/c.lua" })

      -- l opens nothing on a file; h swaps to the segment before, settling on the first,
      -- and closes a submenu before stepping out; <Esc> shuts every level at once.
      assert.same({ "0:c.lua", "0:c.lua", "0:b", "0:a", "0:a", "1:b", "0:a", "1:b", "editor" }, seen.value)
    end)

    it("leave the winbar showing while a file's menu is open", function()
      local seen = boot(dir, dropbar_winbar_probe, { "-c", "edit a/b/c.lua" })

      assert.matches("a.*b.*c%.lua", seen.value)
    end)

    it("preview the file under the cursor in a float that closes with them", function()
      local seen = boot(dir, dropbar_preview_probe, { "-c", "edit a/b/c.lua" })

      assert.same({ shown = { "-- c" }, left = 0 }, seen.value)
    end)
  end)

  describe("symbol outline", function()
    local function write_nested()
      vim.fn.writefile({
        "local M = {}",
        "",
        "function M.outer()",
        "  local function inner()",
        "    return 1",
        "  end",
        "",
        "  return inner()",
        "end",
        "",
        "return M",
      }, dir .. "/nested.lua")
    end

    it("opens focused at the right edge, takes focus back, and closes from inside", function()
      local seen = boot(dir, outline_toggle_probe).value

      local open = { "lua", "lua", "aerial" }
      assert.same({
        { columns = open, focused = "aerial", in_code = false },
        { columns = open, focused = "lua", in_code = true },
        { columns = open, focused = "aerial", in_code = false },
        { columns = { "lua", "lua" }, focused = "lua", in_code = true },
      }, seen)
    end)

    it("selects the innermost symbol around the cursor, or between symbols the one above", function()
      write_nested()
      local seen = boot(dir, outline_follow_probe, { "-c", "edit nested.lua" })

      -- The last from column 0 of the line `inner` starts on, left of its indented start.
      assert.same({ "inner", "M.outer", "M.outer", "inner" }, seen.value)
    end)

    it("moves the code to the selected symbol, once focused and moved, with one jump back", function()
      write_nested()
      local seen = boot(dir, outline_reveal_probe, { "-c", "edit nested.lua" })

      assert.same({
        { line = 8, in_outline = true },
        { line = 4, in_outline = true },
        { line = 3, in_outline = true },
        { line = 4, in_outline = true },
        { line = 4, in_outline = false },
        { line = 8, in_outline = false },
      }, seen.value)
    end)

    it("leaves the tab and statusline naming the file while it has focus", function()
      ---@type { focused: string, tabline: string, statusline: string }
      local seen = boot(dir, outline_names_probe).value[1]

      assert.equal("aerial", seen.focused)
      assert.is_nil(seen.tabline:find("No Name", 1, true))
      assert.matches("probe%.lua", seen.statusline)
    end)

    it("says only that a file without symbols has none", function()
      vim.fn.writefile({ "plain text" }, dir .. "/plain.txt")
      local seen = boot(dir, outline_empty_probe, { "-c", "edit plain.txt" })

      assert.same({ "No symbols" }, seen.value)
    end)
  end)

  it("leaves the symbol outline out of a session, which would restore it empty", function()
    vim.fn.mkdir(dir .. "/sessions")
    local seen = boot(dir, outline_session_probe(dir .. "/sessions"))

    assert.same({ opened = { 2, 2 }, restored = { 1, 1 } }, seen.value)
  end)

  it("keeps dap-view's panel open through :only", function()
    local seen = boot(dir, dap_view_probe)

    assert.is_true(seen.value)
  end)

  it("keeps a dap-view console swapped into an open window through :only", function()
    local seen = boot(dir, dap_console_probe)

    assert.is_true(seen.value)
  end)

  it("locks plugins in the booted checkout's own lockfile", function()
    local seen = boot(dir, reporting("vim.go.packlockfile"))

    assert.equal(root .. "/nvim-pack-lock.json", seen.value)
  end)

  it("loads its own checkout in place of stdpath('config') when booted with -u alone", function()
    -- A sandboxed stdpath("config"), which is never this checkout, even in the main one.
    local env = vim.fn.environ()
    env.XDG_CONFIG_HOME = dir .. "/xdg"
    -- No plugin/ scripts, which add entries of their own ahead of the checkout.
    local cmd =
      { vim.v.progpath, "--headless", "-i", "NONE", "-n", "--cmd", "set noloadplugins", "-u", root .. "/init.lua" }
    vim.list_extend(cmd, { "+lua io.stdout:write(vim.json.encode(vim.opt.rtp:get()))", "+qa!" })

    local result = vim.system(cmd, { cwd = dir, env = env, clear_env = true, text = true }):wait(30000)

    local rtp = vim.json.decode(result.stdout or "")
    assert.same({ root, root .. "/after" }, { rtp[1], rtp[#rtp] }, result.stderr)
    assert.is_false(vim.tbl_contains(rtp, dir .. "/xdg/nvim"))
  end)

  it("scrolls past the end of files and help pages, not floats or scratch splits", function()
    local seen = boot(dir, scrolloffpad_probe)

    assert.same({ file = 1, help = 1, float = 0, scratch = 0 }, seen.value)
  end)

  it("flashes yanks and pastes and tints a hovered link without a palette file", function()
    local seen = boot(dir, feedback_probe)

    assert.same({ FlashYank = true, FlashPaste = true, LinkHover = true, LinkHoverIcon = true }, seen.value)
  end)

  describe("after wt removes the worktree it was in", function()
    -- Under the checkout rather than a temp dir, which mini.sessions skips anyway.
    local probe = root .. "/.tests/session-probe"
    local worktree = probe .. "/repo.feature"
    local trash = probe .. "/repo/.git/wt/trash/feature"
    ---@type string
    local sessions

    before_each(function()
      sessions = dir .. "/sessions"
      vim.fn.mkdir(sessions, "p")
      vim.fn.mkdir(worktree, "p")
      vim.fn.mkdir(vim.fs.dirname(trash), "p")
    end)

    after_each(function()
      vim.fn.delete(probe, "rf")
    end)

    it("writes no session for its new place inside .git", function()
      local seen = boot(dir, leave_probe(worktree, trash, sessions, false))

      assert.same({ written = {}, err = "" }, seen.value)
    end)

    it("writes no session, and raises nothing, once it is deleted", function()
      local seen = boot(dir, leave_probe(worktree, trash, sessions, true))

      assert.same({ written = {}, err = "" }, seen.value)
    end)
  end)

  it("shows a page piped to `nvim +Man!`, not the cwd's README", function()
    vim.fn.writefile({ "# readme" }, dir .. "/README.md")
    local seen = boot(dir, reporting("vim.bo.filetype"), { "+Man!" }, "AWS()\n\nNAME\n  aws -\n")

    assert.equal("man", seen.value)
  end)

  it("paints its own and plugin highlights from the palette's roles", function()
    require("support.palette").write(dir)
    local wrong = {}
    for _, pair in ipairs(boot(dir, palette_probe).pairs) do
      if pair[2] ~= pair[3] then
        table.insert(wrong, ("%s: %s, want %s"):format(unpack(pair)))
      end
    end
    assert.same({}, wrong)
  end)
end)
