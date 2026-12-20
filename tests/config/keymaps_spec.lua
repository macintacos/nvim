require("config.keymaps")

---Press keys through the real mappings and report any error they raised.
---@param keys string
---@return string errmsg
local function press(keys)
  vim.v.errmsg = ""
  vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes(keys, true, false, true), "x", false)
  return vim.v.errmsg
end

---@param cursor integer Line to start on
local function buffer(cursor)
  vim.cmd("enew!")
  vim.api.nvim_buf_set_lines(0, 0, -1, false, { "a", "b", "c" })
  vim.fn.cursor(cursor, 1)
end

describe("move lines", function()
  it("does nothing at the bottom of the buffer", function()
    buffer(3)
    assert.equal("", press("J"))
    assert.same({ "a", "b", "c" }, vim.api.nvim_buf_get_lines(0, 0, -1, false))
  end)

  it("does nothing at the top of the buffer", function()
    buffer(1)
    assert.equal("", press("K"))
    assert.same({ "a", "b", "c" }, vim.api.nvim_buf_get_lines(0, 0, -1, false))
  end)

  it("does nothing for a selection at the bottom of the buffer", function()
    buffer(3)
    assert.equal("", press("VJ<Esc>"))
    assert.same({ "a", "b", "c" }, vim.api.nvim_buf_get_lines(0, 0, -1, false))
  end)

  it("does nothing for a selection at the top of the buffer", function()
    buffer(1)
    assert.equal("", press("VK<Esc>"))
    assert.same({ "a", "b", "c" }, vim.api.nvim_buf_get_lines(0, 0, -1, false))
  end)

  it("stops at the bottom when the count overshoots it", function()
    buffer(1)
    assert.equal("", press("5J"))
    assert.same({ "b", "c", "a" }, vim.api.nvim_buf_get_lines(0, 0, -1, false))
  end)

  it("still swaps neighbouring lines", function()
    buffer(1)
    assert.equal("", press("J"))
    assert.same({ "b", "a", "c" }, vim.api.nvim_buf_get_lines(0, 0, -1, false))
  end)
end)

describe("alt+digit", function()
  after_each(function()
    vim.cmd("silent! tabonly!")
  end)

  it("goes to the tab of that number", function()
    vim.cmd("tabnew | tabnew")
    assert.equal("", press("<A-2>"))
    assert.equal(2, vim.fn.tabpagenr())
  end)

  it("stays put past the last tab", function()
    vim.cmd("tabnew")
    assert.equal("", press("<A-5>"))
    assert.equal(2, vim.fn.tabpagenr())
  end)
end)

describe("visual p", function()
  it("replaces a selection at the end of a line and keeps the register", function()
    vim.cmd("enew!")
    vim.api.nvim_buf_set_lines(0, 0, -1, false, { "foo bar baz" })
    vim.fn.setreg('"', "Z", "v")
    vim.fn.cursor(1, 9)
    assert.equal("", press("viwp"))
    assert.same({ "foo bar Z" }, vim.api.nvim_buf_get_lines(0, 0, -1, false))
    assert.equal("Z", vim.fn.getreg('"'))
  end)

  it("types over a select-mode selection", function()
    vim.cmd("enew!")
    vim.api.nvim_buf_set_lines(0, 0, -1, false, { "foo" })
    vim.fn.cursor(1, 1)
    assert.equal("", press("ve<C-g>p<Esc>"))
    assert.same({ "p" }, vim.api.nvim_buf_get_lines(0, 0, -1, false))
  end)

  it("types y over a select-mode selection", function()
    vim.cmd("enew!")
    vim.api.nvim_buf_set_lines(0, 0, -1, false, { "foo" })
    vim.fn.cursor(1, 1)
    assert.equal("", press("ve<C-g>y<Esc>"))
    assert.same({ "y" }, vim.api.nvim_buf_get_lines(0, 0, -1, false))
  end)

  for _, char in ipairs({ "<", ">", "J", "K" }) do
    it("types " .. char .. " over a select-mode selection", function()
      vim.cmd("enew!")
      vim.api.nvim_buf_set_lines(0, 0, -1, false, { "foo", "bar" })
      vim.fn.cursor(1, 1)
      press("ve<C-g>" .. char .. "<Esc>")
      assert.same({ char, "bar" }, vim.api.nvim_buf_get_lines(0, 0, -1, false))
    end)
  end
end)
