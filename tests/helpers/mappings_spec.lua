local mappings = require("helpers.mappings")

describe("mappings.buffer_group", function()
  ---@type integer
  local buf
  ---@type table[]
  local added
  ---@type string?
  local localleader

  before_each(function()
    localleader = vim.g.maplocalleader
    vim.g.maplocalleader = ","
    buf = vim.api.nvim_create_buf(false, true)
    added = {}
    package.loaded["which-key"] = {
      add = function(spec)
        vim.list_extend(added, spec)
      end,
    }
  end)

  after_each(function()
    package.loaded["which-key"] = nil
    vim.g.maplocalleader = localleader
    vim.api.nvim_buf_delete(buf, { force = true })
  end)

  local function group()
    -- selene: allow(mixed_table) -- buffer_group takes which-key's spec shape
    mappings.buffer_group(buf, { "<localleader>", group = "rust", icon = "R" }, {
      { "<localleader>r", "<Cmd>echo 'run'<CR>", desc = "Run", icon = "r" },
      { "<localleader>v", "<Cmd>echo 'sel'<CR>", mode = "x", desc = "Selection", icon = "v" },
    })
  end

  ---The mapping of `lhs` in `mode` as buffer `b` sees it.
  ---@param b integer
  ---@param lhs string
  ---@param mode string
  ---@return table
  local function maparg_in(b, lhs, mode)
    return vim.api.nvim_buf_call(b, function()
      return vim.fn.maparg(lhs, mode, false, true)
    end)
  end

  ---Wait until every callback queued so far has run.
  local function flush()
    local flushed = false
    vim.schedule(function()
      flushed = true
    end)
    assert.is_true(vim.wait(1000, function()
      return flushed
    end))
  end

  it("maps each key in its mode, with its description, in the buffer alone", function()
    group()

    local run = maparg_in(buf, ",r", "n")
    assert.equal("Run", run.desc)
    assert.equal(1, run.buffer)
    assert.equal("Selection", maparg_in(buf, ",v", "x").desc)
    assert.same({}, maparg_in(buf, ",v", "n"))

    local other = vim.api.nvim_create_buf(false, true)
    assert.same({}, maparg_in(other, ",r", "n"))
    vim.api.nvim_buf_delete(other, { force = true })
  end)

  it("gives which-key the group and every key's icon, scoped to the buffer", function()
    group()
    flush()

    -- selene: allow(mixed_table) -- which-key's spec shape
    assert.same({
      { "<localleader>", group = "rust", icon = "R", buffer = buf },
      { "<localleader>r", icon = "r", buffer = buf },
      { "<localleader>v", mode = "x", icon = "v", buffer = buf },
    }, added)
  end)

  it("leaves which-key alone once the buffer is gone", function()
    group()
    vim.api.nvim_buf_delete(buf, { force = true })
    buf = vim.api.nvim_create_buf(false, true)
    flush()

    assert.same({}, added)
  end)
end)
