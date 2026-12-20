vim.g.maplocalleader = ","
require("config.keymaps")
require("plugins.multicursor").setup()

local ns = vim.api.nvim_create_namespace("nvim.multicursor")

---@param keys string
local function press(keys)
  vim.api.nvim_feedkeys(vim.keycode(keys), "xt", false)
end

---@param lines string[]
---@param cursor? [integer, integer]
local function buffer(lines, cursor)
  vim.cmd("enew!")
  vim.api.nvim_buf_set_lines(0, 0, -1, false, lines)
  vim.api.nvim_win_set_cursor(0, cursor or { 1, 0 })
end

---The extra cursors, as `{ line, col }` with a 1-based line and 0-based col.
---@return [integer, integer][]
local function cursors()
  return vim.tbl_map(function(mark)
    return { mark[2] + 1, mark[3] }
  end, vim.api.nvim_buf_get_extmarks(0, ns, 0, -1, {}))
end

---@return string[]
local function lines()
  return vim.api.nvim_buf_get_lines(0, 0, -1, false)
end

describe("multicursor", function()
  it("adds cursors below that follow motions", function()
    buffer({ "foo", "bar", "", "baz" })
    press("<C-j><C-j>")
    assert.same({ { 1, 0 }, { 2, 0 } }, cursors())
    assert.is_true(vim.bo.follow)
    press("ix<Esc>")
    assert.same({ "xfoo", "xbar", "x", "baz" }, lines())
  end)

  it("adds cursors above", function()
    buffer({ "foo", "bar", "baz" }, { 3, 0 })
    press("<C-k>ix<Esc>")
    assert.same({ "foo", "xbar", "xbaz" }, lines())
  end)

  it("adds [count] cursors below at once", function()
    buffer({ "a", "b", "c", "d" })
    press("3<C-j>")
    assert.same({ { 1, 0 }, { 2, 0 }, { 3, 0 } }, cursors())
    assert.same({ 4, 0 }, vim.api.nvim_win_get_cursor(0))
  end)

  it("skips lines too short to reach the cursor's column", function()
    buffer({ "foo bar", "", "foo baz" }, { 1, 4 })
    press("<C-j>ix<Esc>")
    assert.same({ "foo xbar", "", "foo xbaz" }, lines())
  end)

  it("adds the word under the cursor, then its next whole-word match", function()
    buffer({ "foo bar foobar", "foo" }, { 1, 1 })
    press("<C-n>ciwZ<Esc>")
    assert.same({ "Z bar foobar", "Z" }, lines())
  end)

  it("adds the word under the cursor, then its previous match", function()
    buffer({ "foo bar", "foo" }, { 2, 0 })
    press("gNciwZ<Esc>")
    assert.same({ "Z bar", "Z" }, lines())
  end)

  it("adds a selection on the previous match of the selected text", function()
    buffer({ "foo bar foo" }, { 1, 8 })
    press("viwgNcZ<Esc>")
    assert.same({ "Z bar Z" }, lines())
  end)

  it("adds a cursor on every match", function()
    buffer({ "foo bar foo", "foo" })
    press("gAciwA<Esc>")
    assert.same({ "A bar A", "A" }, lines())
  end)

  it("adds a selection on the next match of the selected text", function()
    buffer({ "foo.bar fooXbar foo.bar" })
    press("v6l<C-n>cZ<Esc>")
    assert.same({ "Z fooXbar Z" }, lines())
  end)

  it("adds a selection on every match of the selected text", function()
    buffer({ "foo bar foo", "foo" })
    press("viwgAcG<Esc>")
    assert.same({ "G bar G", "G" }, lines())
  end)

  it("inserts at the start of each selected line", function()
    buffer({ "foo", "  bar" })
    press("VjI- <Esc>")
    assert.same({ "- foo", "  - bar" }, lines())
  end)

  it("inserts at a block's left edge, whichever side the cursor is on", function()
    buffer({ "abcdef", "abcdef" }, { 1, 3 })
    press("<C-v>jhI|<Esc>")
    assert.same({ "ab|cdef", "ab|cdef" }, lines())
  end)

  it("appends at a block's right edge, whichever side the cursor is on", function()
    buffer({ "abcdef", "abcdef" }, { 1, 3 })
    press("<C-v>jhA|<Esc>")
    assert.same({ "abcd|ef", "abcd|ef" }, lines())
  end)

  it("keeps the cursors through a yank", function()
    buffer({ "foo bar foo" })
    press("viw<C-n>y")
    assert.same({ { 1, 0 } }, cursors())
  end)

  it("clears the cursors on <Esc>", function()
    buffer({ "a", "b" })
    press("<C-j><Esc>")
    assert.same({}, cursors())
  end)

  it("lets a toggled cursor's <Esc> resume following before clearing", function()
    buffer({ "foo", "bar" })
    press("viw<C-q>j<Esc>")
    assert.same({ { 1, 2 } }, cursors())
    assert.is_true(vim.bo.follow)
    press("<Esc>")
    assert.same({}, cursors())
  end)

  it("rotates the primary through the cursors", function()
    buffer({ "a", "b", "c" })
    press("<C-j><C-j><Right>")
    assert.same({ 1, 0 }, vim.api.nvim_win_get_cursor(0))
    press("<Right><Right>")
    assert.same({ 3, 0 }, vim.api.nvim_win_get_cursor(0))
  end)

  it("rotates backward from the last cursor added", function()
    buffer({ "a", "b", "c" })
    press("<C-j><C-j><Left>")
    assert.same({ 2, 0 }, vim.api.nvim_win_get_cursor(0))
  end)

  it("moves [count] columns on <Left> and <Right> without cursors", function()
    buffer({ "abcdef" })
    press("4<Right>")
    assert.same({ 1, 4 }, vim.api.nvim_win_get_cursor(0))
    press("3<Left>")
    assert.same({ 1, 1 }, vim.api.nvim_win_get_cursor(0))
  end)

  it("drops the primary's position from the cursors", function()
    buffer({ "a", "b", "c" })
    press("<C-j><C-j>,cdix<Esc>")
    assert.same({ "xa", "xb", "c" }, lines())
  end)

  it("aligns the cursors into one column", function()
    buffer({ "a = 1", "bbb = 2" })
    press("f=<C-j>f=,ca")
    assert.same({ "a   = 1", "bbb = 2" }, lines())
  end)

  it("leaves cursors that already share a column unmodified on ,ca", function()
    buffer({ "a = 1", "b = 2" })
    press("f=<C-j>")
    vim.bo.modified = false
    press(",ca")
    assert.is_false(vim.bo.modified)
  end)

  it("leaves the buffer and cursor alone on ,cd and ,ca without cursors", function()
    buffer({ "a", "b", "c" })
    press("<C-j><C-j><Esc>")
    vim.bo.modified = false
    press(",cd,ca")
    assert.same({ 3, 0 }, vim.api.nvim_win_get_cursor(0))
    assert.is_false(vim.bo.modified)
  end)

  it("toggles a cursor in Normal mode on <C-q>", function()
    buffer({ "foo", "bar" })
    press("<C-q>")
    assert.same({ { 1, 0 } }, cursors())
  end)
end)
