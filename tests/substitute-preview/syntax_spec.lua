local syntax = require("plugins.substitute-preview.syntax")

describe("substitute-preview syntax", function()
  local get = vim.treesitter.query.get
  local buf = 0

  before_each(function()
    buf = vim.api.nvim_create_buf(false, true)
    vim.api.nvim_buf_set_lines(buf, 0, -1, false, { "local user = {}", "return user" })
    vim.bo[buf].filetype = "lua"
  end)

  after_each(function()
    vim.treesitter.query.get = get
    vim.api.nvim_buf_delete(buf, { force = true })
  end)

  it("colors the shown rows", function()
    local colors = syntax.colors(buf, { 1 })

    assert.is_nil(colors[0])
    assert.is_true(#colors[1] > 0)
  end)

  it("shows plain text when the highlights query fails to load", function()
    vim.treesitter.query.get = function()
      error("invalid node type")
    end

    assert.same({}, syntax.colors(buf, { 0, 1 }))
  end)
end)
