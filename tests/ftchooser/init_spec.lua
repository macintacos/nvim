local ftchooser = require("plugins.ftchooser")

describe("ftchooser.set_filetype", function()
  local notify, warnings
  ---@type string
  local state
  ---@type integer
  local buf

  before_each(function()
    notify = vim.notify
    warnings = {}
    vim.notify = function(msg, level)
      if level == vim.log.levels.WARN then
        warnings[#warnings + 1] = msg
      end
    end
    state = vim.fn.stdpath("state") --[[@as string]]
    vim.fn.mkdir(state, "p")
    buf = vim.api.nvim_create_buf(true, false)
    vim.api.nvim_buf_set_name(buf, vim.fn.tempname() .. ".json")
  end)

  after_each(function()
    vim.notify = notify
    vim.fn.setfperm(state, "rwxr-xr-x")
    vim.api.nvim_buf_delete(buf, { force = true })
  end)

  it("sets the filetype and warns when it cannot be remembered", function()
    vim.fn.setfperm(state, "r-xr-xr-x")

    ftchooser.set_filetype(buf, "jsonc")

    assert.equal("jsonc", vim.bo[buf].filetype)
    assert.equal(1, #warnings)
  end)
end)
