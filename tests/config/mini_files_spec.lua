local root = vim.fn.fnamemodify(assert(debug.getinfo(1, "S")).source:sub(2), ":p:h:h:h")
vim.opt.rtp:prepend(require("support.deps").path("mini.files"))
local pack_add = vim.pack.add
vim.pack.add = function() end
local ok, err = pcall(dofile, root .. "/plugin/mini/files.lua")
vim.pack.add = pack_add
assert(ok, err)

---@param keys string
local function press(keys)
  vim.api.nvim_feedkeys(keys, "x", false)
end

---Entry names in the current explorer buffer, pending edits included.
---@return string[]
local function names()
  return vim.tbl_map(function(line)
    return line:match("^/.-/.-/(.*)$") or line
  end, vim.api.nvim_buf_get_lines(0, 0, -1, false))
end

---@param name string
local function cursor_to(name)
  local row = vim.fn.index(names(), name) + 1
  assert(row > 0, name)
  vim.api.nvim_win_set_cursor(0, { row, 0 })
end

describe("mini.files yy / p", function()
  local dir ---@type string

  before_each(function()
    dir = vim.fn.tempname()
    vim.fn.mkdir(dir .. "/sub", "p")
    vim.fn.writefile({ "hello" }, dir .. "/foo.lua")
    MiniFiles.open(dir, false)
    cursor_to("foo.lua")
  end)

  after_each(function()
    MiniFiles.close()
    vim.fn.delete(dir, "rf")
  end)

  it("puts the entry's path in the register, to paste outside the explorer", function()
    local path = assert(MiniFiles.get_fs_entry()).path

    press("yy")

    assert.equal(path, vim.fn.getreg('"'))
  end)

  -- Synchronizing reads a pasted line that keeps the source's path index as a
  -- copy, so checking the line checks the copy.
  it("pastes numbered copies into the same directory", function()
    local line = vim.api.nvim_get_current_line()

    press("yy")
    press("p")
    press("p")

    local prefix = line:match("^/.-/.-/")
    assert.same({ "sub", "foo.lua", "foo (1).lua", "foo (2).lua" }, names())
    assert.equal(prefix .. "foo (2).lua", vim.api.nvim_get_current_line())
  end)

  it("counts a copy of a copy from the original name", function()
    vim.fn.writefile({}, dir .. "/foo (1).lua")
    MiniFiles.open(dir, false)
    cursor_to("foo (1).lua")

    press("yy")
    press("p")

    assert.equal("foo (2).lua", names()[vim.fn.line(".")])
  end)

  it("keeps the name in another directory", function()
    press("yy")
    cursor_to("sub")
    MiniFiles.go_in()
    press("p")

    assert.equal("foo.lua", names()[vim.fn.line(".")])
  end)

  it("pastes nothing once something else is yanked", function()
    press("yy")
    vim.fn.setreg('"', "other text")
    local before = names()

    press("p")

    assert.same(before, names())
  end)
end)
