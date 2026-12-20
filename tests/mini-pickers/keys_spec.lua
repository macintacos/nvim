vim.opt.rtp:prepend(require("support.deps").path("mini.pick"))
require("mini.pick").setup()

local keys = require("plugins.mini-pickers.keys")

---Read one key fed as `key`, as mini.pick does, and return what the listener saw.
---@param key string
---@return string[]
local function read(key)
  local seen = {}
  keys.on_key("spec", function(k)
    table.insert(seen, k)
  end)
  vim.api.nvim_feedkeys(key, "t", false)
  vim.fn.getcharstr()
  keys.on_key("spec", nil)
  return seen
end

describe("keys", function()
  local is_picker_active = MiniPick.is_picker_active

  after_each(function()
    MiniPick.is_picker_active = is_picker_active
  end)

  it("leaves getcharstr alone until installed", function()
    local before = vim.fn.getcharstr
    package.loaded["plugins.mini-pickers.keys"] = nil
    require("plugins.mini-pickers.keys")
    package.loaded["plugins.mini-pickers.keys"] = keys
    assert.equal(before, vim.fn.getcharstr)
  end)

  it("hands each key read while a picker is open to the listeners", function()
    keys.install()
    keys.install()
    MiniPick.is_picker_active = function()
      return true
    end
    assert.same({ "b" }, read("b"))
  end)

  it("hands keys read with no picker open to no listener", function()
    keys.install()
    assert.same({}, read("a"))
  end)
end)
