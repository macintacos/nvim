local flash = require("helpers.operator_flash")

---The highlight group, and its colors, that the flash's extmark draws with.
---@return { group: string, bg: string?, fg: string? }?
local function drawn()
  local mark = vim.api.nvim_buf_get_extmarks(0, -1, 0, -1, { details = true })[1]
  if not mark then
    return nil
  end
  local group = assert(mark[4]).hl_group --[[@as string]]
  local hl = vim.api.nvim_get_hl(0, { name = group, link = false })
  return {
    group = group,
    bg = hl.bg and ("#%06x"):format(hl.bg),
    fg = hl.fg and ("#%06x"):format(hl.fg),
  }
end

describe("operator_flash.fade", function()
  it("fades the flash's hue out of the background", function()
    assert.same({ { bg = "#333333" }, { bg = "#1c1c1c" }, { bg = "#0d0d0d" } }, flash._fade(0xffffff, 0x000000))
  end)

  it("is empty when either color has no background", function()
    assert.same({}, flash._fade(nil, 0x000000))
    assert.same({}, flash._fade(0xffffff, nil))
  end)
end)

describe("operator_flash.region", function()
  before_each(function()
    vim.cmd("enew!")
    vim.api.nvim_buf_set_lines(0, 0, -1, false, { "foo bar" })
    vim.api.nvim_set_hl(0, "Normal", { bg = "#000000", fg = "#eeeeee" })
    vim.api.nvim_set_hl(0, "FlashYank", { bg = "#ffffff", fg = "#000000" })
    flash.set_fade_hl("FlashYank")
    vim.api.nvim_create_autocmd("TextYankPost", {
      group = vim.api.nvim_create_augroup("flash_spec", { clear = true }),
      callback = function()
        flash.region("FlashYank")
      end,
    })
  end)

  after_each(function()
    vim.api.nvim_del_augroup_by_name("flash_spec")
  end)

  it("flashes solid, fades to a tint without a foreground, then clears", function()
    vim.api.nvim_feedkeys("yiw", "xt", false)

    assert.same({ group = "FlashYankFrame", bg = "#ffffff", fg = "#000000" }, drawn())
    assert.is_true(vim.wait(500, function()
      local d = drawn()
      return d ~= nil and d.bg == "#333333"
    end, 5))
    assert.is_nil(assert(drawn()).fg)
    assert.is_true(vim.wait(500, function()
      return drawn() == nil
    end, 5))
  end)

  it("starts solid again when a second yank lands mid-fade", function()
    vim.api.nvim_feedkeys("yiw", "xt", false)
    assert.is_true(vim.wait(500, function()
      local d = drawn()
      return d ~= nil and d.fg == nil
    end, 5))

    vim.api.nvim_feedkeys("yiw", "xt", false)

    assert.same({ group = "FlashYankFrame", bg = "#ffffff", fg = "#000000" }, drawn())
  end)

  it("leaves the frame group alone while a macro replays", function()
    vim.api.nvim_set_hl(0, "FlashYankFrame", { bg = "#123456" })
    vim.fn.setreg("q", "yiw")

    vim.api.nvim_feedkeys("@q", "xt", false)

    assert.same({ bg = 0x123456 }, vim.api.nvim_get_hl(0, { name = "FlashYankFrame" }))
  end)
end)

describe("operator_flash.set_fade_hl", function()
  it("defines the fade steps from the flash's current colors", function()
    vim.api.nvim_set_hl(0, "Normal", { bg = "#000000" })
    vim.api.nvim_set_hl(0, "FlashYank", { bg = "#ffffff" })

    flash.set_fade_hl("FlashYank")

    assert.same({ bg = 0x333333 }, vim.api.nvim_get_hl(0, { name = "FlashYankFade1" }))
  end)
end)
