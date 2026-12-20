require("config.autocmds")

---The highlight groups of the marks drawn in the current buffer.
---@return string[]
local function drawn_groups()
  return vim.tbl_map(function(mark)
    return assert(mark[4]).hl_group
  end, vim.api.nvim_buf_get_extmarks(0, -1, 0, -1, { details = true }))
end

describe("operator flash", function()
  before_each(function()
    vim.cmd("enew!")
    vim.api.nvim_buf_set_lines(0, 0, -1, false, { "foo bar" })
    vim.fn.cursor(1, 1)
  end)

  it("flashes a yank", function()
    vim.api.nvim_feedkeys("yiw", "xt", false)

    assert.same({ "FlashYankFrame" }, drawn_groups())
  end)

  it("does not flash a delete", function()
    vim.api.nvim_feedkeys("diw", "xt", false)

    assert.same({}, drawn_groups())
  end)

  it("flashes a put", function()
    vim.fn.setreg('"', "baz")

    vim.api.nvim_feedkeys("p", "xt", false)

    assert.same({ "FlashPasteFrame" }, drawn_groups())
  end)
end)
