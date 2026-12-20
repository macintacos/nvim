local preview = require("plugins.substitute-preview")

local LINES = {
  "local user = {}",
  "-- the user's name",
  "local name = user.name",
  "return name",
}

---The preview's float, or nil while none is open.
---@return integer?
local function float()
  for _, win in ipairs(vim.api.nvim_list_wins()) do
    if vim.fn.win_gettype(win) == "popup" then
      return win
    end
  end
end

---The preview's float, failing the spec when none is open.
---@return integer
local function open_float()
  local win = float()
  assert.is_not_nil(win)
  return win --[[@as integer]]
end

---@return string[]
local function float_lines()
  return vim.api.nvim_buf_get_lines(vim.api.nvim_win_get_buf(open_float()), 0, -1, false)
end

---The float's extmarks on `row`, with their details.
---@param row integer 0-indexed
---@return vim.api.keyset.extmark_details[]
local function marks(row)
  local buf = vim.api.nvim_win_get_buf(open_float())
  return vim.tbl_map(function(mark)
    return vim.tbl_extend("force", mark[4] or {}, { col = mark[3] })
  end, vim.api.nvim_buf_get_extmarks(buf, -1, { row, 0 }, { row, -1 }, { details = true })) --[[@as vim.api.keyset.extmark_details[] ]]
end

---The first of `row`'s extmarks that `pred` accepts.
---@param row integer
---@param pred fun(mark: table): boolean
---@return table?
local function find(row, pred)
  for _, mark in ipairs(marks(row)) do
    if pred(mark) then
      return mark
    end
  end
end

describe("substitute-preview", function()
  before_each(function()
    vim.cmd("enew!")
    vim.api.nvim_buf_set_lines(0, 0, -1, false, LINES)
    vim.bo.filetype = "lua"
    vim.o.winborder = "rounded"
  end)

  local lines, columns = vim.o.lines, vim.o.columns
  local child ---@type integer?

  after_each(function()
    if child then
      vim.fn.jobstop(child)
      child = nil
    end
    vim.o.lines, vim.o.columns = lines, columns
    preview._close()
    vim.cmd("bwipeout!")
  end)

  it("lists each line the substitute changes, counted in the title", function()
    preview._update("1,3s/user/person/")

    assert.same({ "local user = {}", "-- the user's name", "local name = user.name" }, float_lines())
    assert.same({ { " 3 matches on 3 lines " } }, vim.api.nvim_win_get_config(open_float()).title)
  end)

  it("strikes the matched text and inserts the replacement after it", function()
    preview._update("1,3s/user/person/")

    local struck = find(0, function(mark)
      return mark.hl_group == "SubstitutePreviewDelete"
    end)
    assert.same({ 6, 10 }, { struck and struck.col, struck and struck.end_col })
    local added = find(0, function(mark)
      return mark.virt_text ~= nil
    end)
    assert.equal(10, added and added.col)
    assert.equal("person", added and added.virt_text[1][1])
  end)

  it("keeps the file's syntax colors", function()
    preview._update("1,3s/user/person/")

    assert.is_not_nil(find(0, function(mark)
      return mark.col == 0 and vim.startswith(mark.hl_group or "", "@keyword")
    end))
    assert.is_not_nil(find(1, function(mark)
      return vim.startswith(mark.hl_group or "", "@comment")
    end))
  end)

  it("keeps search highlighting off its bands", function()
    preview._update("1,3s/user/person/")

    local winhighlight = vim.wo[open_float()].winhighlight
    for _, group in ipairs({ "Search", "CurSearch", "IncSearch" }) do
      local target = winhighlight:match("%f[%w]" .. group .. ":([%w_]+)")
      assert.is_not_nil(target)
      assert.same({}, vim.api.nvim_get_hl(0, { name = target }))
    end
  end)

  it("marks only the matches until the replacement is typed", function()
    preview._update("1,3s/user")

    assert.is_not_nil(find(0, function(mark)
      return mark.hl_group == "SubstitutePreviewMatch"
    end))
    assert.is_nil(find(0, function(mark)
      return mark.virt_text ~= nil
    end))
  end)

  it("says so when nothing in the range matches", function()
    preview._update("1,3s/nothing/")

    assert.same({ " No matches in lines 1–3" }, float_lines())
  end)

  it("shows the error of a pattern Vim can't compile", function()
    preview._update("1,3s/\\(/x/")

    assert.same({ " E54: Unmatched \\(" }, float_lines())
  end)

  it("shows up to 20 lines and counts the rest in its footer", function()
    vim.o.lines = 90
    vim.api.nvim_buf_set_lines(0, 0, -1, false, vim.split(("user\n"):rep(25), "\n", { trimempty = true }))

    preview._update("%s/user/person/")

    local win = open_float()
    assert.equal(20, #float_lines())
    assert.equal(20, vim.api.nvim_win_get_height(win))
    assert.same({ { " 5 more lines " } }, vim.api.nvim_win_get_config(win).footer)
  end)

  it("fits a short editor and counts the lines it leaves out", function()
    vim.o.lines = 10
    vim.api.nvim_buf_set_lines(0, 0, -1, false, vim.split(("user\n"):rep(25), "\n", { trimempty = true }))

    preview._update("%s/user/person/")

    local win = open_float()
    assert.equal(5, vim.api.nvim_win_get_height(win))
    assert.same({ { " 20 more lines " } }, vim.api.nvim_win_get_config(win).footer)
  end)

  it("counts the lines that wrapping pushes out of the float", function()
    vim.o.lines, vim.o.columns = 30, 80
    vim.api.nvim_buf_set_lines(0, 0, -1, false, vim.split(((" x"):rep(80) .. "\n"):rep(15), "\n", { trimempty = true }))

    preview._update("%s/x/y/")

    local win = open_float()
    local shown = vim.api.nvim_win_get_height(win)
    assert.is_true(shown <= 20)
    assert.equal(shown, vim.api.nvim_win_text_height(win, {}).all)
    local unseen = 15 - #float_lines()
    assert.is_true(unseen > 0)
    assert.same({ { (" %d more lines "):format(unseen) } }, vim.api.nvim_win_get_config(win).footer)
  end)

  it("numbers each row with its source line", function()
    preview._update("2,3s/user/person/")

    local win = open_float()
    local stc = vim.wo[win].statuscolumn
    local function at(lnum)
      return vim.api.nvim_eval_statusline(stc, { winid = win, use_statuscol_lnum = lnum }).str
    end
    assert.equal(" 2 ▏", at(1))
    assert.equal(" 3 ▏", at(2))
  end)

  it("reuses the last search for an empty pattern", function()
    vim.fn.setreg("/", "name")

    preview._update("1,4s//x/")

    assert.same({ "-- the user's name", "local name = user.name", "return name" }, float_lines())
  end)

  it("previews the lines a trailing count covers", function()
    preview._update("1s/e/E/ 3")

    assert.same({ "local user = {}", "-- the user's name", "local name = user.name" }, float_lines())
  end)

  it("says when the pattern holds an atom it can't preview", function()
    preview._update("1,3s/\\%Vuser/x/")

    assert.same({ " \\%V can't be previewed" }, float_lines())
  end)

  it("shows a line break for \\r and a NUL for \\n in the replacement", function()
    preview._update("1s/user/a\\rb\\nc/")

    local added = find(0, function(mark)
      return mark.virt_text ~= nil
    end)
    assert.equal("a⏎b^@c", added and added.virt_text[1][1])
  end)

  it("closes when the command line stops being a substitute", function()
    preview._update("1,3s/user/person/")
    preview._update("echo 1")

    assert.is_nil(float())
  end)

  it("counts as lower bounds once the scan runs out of time", function()
    vim.o.lines = 90
    vim.api.nvim_buf_set_lines(0, 0, -1, false, vim.split(("user\n"):rep(1500), "\n", { trimempty = true }))
    local calls = 0
    local function clock()
      calls = calls + 1
      return calls == 1 and 0 or 1e12
    end

    preview._update("%s/user/person/", clock)

    local win = open_float()
    assert.equal(20, #float_lines())
    assert.same({ { " 1000+ matches on 1000+ lines " } }, vim.api.nvim_win_get_config(win).title)
    assert.same({ { " 980+ more lines " } }, vim.api.nvim_win_get_config(win).footer)
  end)

  it("closes when the command line closes", function()
    preview.setup()
    preview._update("1,3s/user/person/")

    vim.api.nvim_exec_autocmds("CmdlineLeave", { group = "SubstitutePreview", pattern = ":" })

    assert.is_nil(float())
  end)

  it("gives the replacement the color the match had", function()
    preview._update("1s/user/person/")

    local added = find(0, function(mark)
      return mark.virt_text ~= nil
    end)
    local hl = added and added.virt_text[1][2]
    assert.equal("table", type(hl))
    assert.is_true(vim.startswith(hl[1], "@variable"))
    assert.equal("SubstitutePreviewAdd", hl[2])
  end)

  it("takes the row a hidden statusline frees", function()
    vim.o.lines = 10
    vim.api.nvim_buf_set_lines(0, 0, -1, false, vim.split(("user\n"):rep(25), "\n", { trimempty = true }))
    local laststatus = vim.o.laststatus
    vim.o.laststatus = 0

    preview._update("%s/user/person/")

    vim.o.laststatus = laststatus
    assert.equal(6, vim.api.nvim_win_get_height(open_float()))
  end)

  it("gives up a row to a shown tabline", function()
    vim.o.lines = 10
    vim.api.nvim_buf_set_lines(0, 0, -1, false, vim.split(("user\n"):rep(25), "\n", { trimempty = true }))
    local showtabline = vim.o.showtabline
    vim.o.showtabline = 2

    preview._update("%s/user/person/")

    vim.o.showtabline = showtabline
    assert.equal(4, vim.api.nvim_win_get_height(open_float()))
  end)

  -- 'inccommand' previews only what's typed, so this types into a child Neovim.
  it("draws the key typed last, after 'inccommand' draws its own preview", function()
    local root = vim.fn.fnamemodify(assert(debug.getinfo(1, "S")).source:sub(2), ":p:h:h:h")
    child = vim.fn.jobstart({ vim.v.progpath, "--embed", "--headless", "--clean", "-n", "-i", "NONE" }, {
      rpc = true,
    })
    vim.rpcrequest(
      child,
      "nvim_exec_lua",
      [[
        vim.opt.rtp:prepend(...)
        vim.o.inccommand = "nosplit"
        require("plugins.substitute-preview").setup()
        vim.api.nvim_buf_set_lines(0, 0, -1, false, { "vim one" })
      ]],
      { root }
    )
    ---@return string
    local function screen()
      return vim.rpcrequest(
        child,
        "nvim_exec_lua",
        [[
          local cells = {}
          for row = 1, vim.o.lines do
            for col = 1, vim.o.columns do
              cells[#cells + 1] = vim.fn.screenstring(row, col)
            end
            cells[#cells + 1] = "\n"
          end
          return table.concat(cells)
        ]],
        {}
      ) --[[@as string]]
    end
    local function shows(text)
      return vim.wait(2000, function()
        return screen():find(text, 1, true) ~= nil
      end)
    end

    vim.rpcrequest(child, "nvim_input", ":s/vim/ab")
    local typed = shows("vimab one")
    vim.rpcrequest(child, "nvim_input", "c")
    local drawn = shows("vimabc one")

    assert.is_true(typed)
    assert.is_true(drawn)
  end)
end)
