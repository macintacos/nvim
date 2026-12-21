vim.opt.rtp:prepend(require("support.deps").path("mini.pick"))

---A mapping that types `key` again, as plugin/mini/pick.lua's aliases do.
---@param key string
---@return fun()
local function alias(key)
  return function()
    vim.api.nvim_feedkeys(vim.keycode(key), "it", false)
  end
end

-- The config's Tab aliases, which displace mini.pick's preview and info toggles.
require("mini.pick").setup({
  mappings = {
    toggle_preview = "<M-p>",
    toggle_info = "<M-i>",
    move_down_tab = { char = "<Tab>", func = alias("<C-n>") },
    move_up_shift_tab = { char = "<S-Tab>", func = alias("<C-p>") },
  },
})
require("plugins.mini-pickers").setup()

local wrk_refs = require("plugins.wrk-refs")
local paths = require("helpers.paths")

-- A stub `wrk` with one task in this repo and one keyed task elsewhere, whose
-- `show` gives it two criteria.
local STUB = [[#!/bin/sh
case "$*" in
  find*--any-repo*) printf '%s' '{"ok":true,"data":{"tasks":[
    {"id":"01HERE","goal":"Fix the picker","state":"in_progress","phase":"planning"},
    {"id":"01THERE","key":"linear:EXC-2768","url":"https://linear.app/macintacos/issue/EXC-2768",
     "goal":"Track dispatch runs","state":"done","phase":"merged","repo":"github.com/macintacos/dotfiles"}]}}' ;;
  find*) printf '%s' '{"ok":true,"data":{"tasks":[
    {"id":"01HERE","goal":"Fix the picker","state":"in_progress","phase":"planning"}]}}' ;;
  show*) printf '%s' '{"ok":true,"data":{"id":"01THERE","key":"linear:EXC-2768","goal":"Track dispatch runs",
    "state":"done","phase":"merged","refs":[],"relations":[],"comments":[],"criteria":[
    {"id":"01CRIT1","body":"records the parent session","met":true},
    {"id":"01CRIT2","body":"documents the ledger","met":false}]}}' ;;
esac
]]

---Make a markdown buffer of `lines` current, with the cursor at `row`, `col` (from 1, from 0).
---@param lines string[]
---@param row integer
---@param col integer
local function markdown(lines, row, col)
  vim.cmd.enew()
  vim.bo.filetype = "markdown"
  vim.api.nvim_buf_set_lines(0, 0, -1, false, lines)
  vim.api.nvim_win_set_cursor(0, { row, col })
end

describe("wrk-refs", function()
  describe("_in_code", function()
    before_each(function()
      markdown({ "see @@ here", "", "```diff", "@@ -1 +1 @@", "```", "", "run `a@@b` now" }, 1, 0)
    end)

    it("is false in prose", function()
      assert.is_false(wrk_refs._in_code(0, 0, 4))
    end)

    it("is true in a fenced block", function()
      assert.is_true(wrk_refs._in_code(0, 3, 1))
    end)

    it("is true in an inline code span", function()
      assert.is_true(wrk_refs._in_code(0, 6, 6))
    end)
  end)

  describe("at", function()
    -- Normal mode can't put the cursor past a line's end, so each line has a
    -- character after the cursor, as text after the insert point would be.
    it("types a lone @", function()
      markdown({ "see x" }, 1, 4)
      assert.equal("@", wrk_refs.at())
    end)

    it("opens the picker after another @", function()
      markdown({ "see @x" }, 1, 5)
      assert.matches("^@<Cmd>.*pick%(%)<CR>$", wrk_refs.at())
    end)

    it("types the @ in code", function()
      markdown({ "```", "@", "```" }, 2, 1)
      assert.equal("@", wrk_refs.at())
    end)
  end)

  describe("pick", function()
    ---@type string
    local bin
    local path, copy, copied

    before_each(function()
      bin = vim.fn.tempname()
      vim.fn.mkdir(bin, "p")
      vim.fn.writefile(vim.split(STUB, "\n"), bin .. "/wrk")
      vim.fn.setfperm(bin .. "/wrk", "rwxr-xr-x")
      path, copy = vim.env.PATH, paths.copy
      vim.env.PATH = bin .. ":" .. path
      copied = nil
      paths.copy = function(text, label)
        copied = { text = text, label = label }
      end
      markdown({ "see @@ now" }, 1, 6)
    end)

    after_each(function()
      vim.env.PATH, paths.copy = path, copy
      vim.fn.delete(bin, "rf")
    end)

    ---Open the picker and run `steps`, each once the open picker has its items:
    ---mini.pick sets them after it opens, and a move before then does nothing.
    ---@param steps fun()[]
    local function drive(steps)
      require("support.pick").drive(
        wrk_refs.pick,
        vim.tbl_map(function(fn)
          return function()
            vim.wait(1000, function()
              return (MiniPick.get_picker_matches() or {}).all ~= nil
            end)
            fn()
          end
        end, steps)
      )
    end

    ---Open the picker and press `keys`, one string per step.
    ---@param keys string[]
    local function press(keys)
      drive(vim.tbl_map(function(k)
        return function()
          vim.api.nvim_input(k)
        end
      end, keys))
    end

    it("lists this repo's tasks above the others", function()
      local listed
      drive({
        function()
          listed = vim.tbl_map(function(row)
            return row.task.id
          end, assert(MiniPick.get_picker_matches()).all)
        end,
      })
      assert.same({ "01HERE", "01THERE" }, listed)
    end)

    it("types the query in insert mode, even the keys normal mode runs", function()
      local query
      drive({
        function()
          vim.api.nvim_input("tw")
        end,
        function()
          query = table.concat(assert(MiniPick.get_picker_query()))
        end,
      })
      assert.equal("tw", query)
      assert.equal("see @@ now", vim.api.nvim_get_current_line())
    end)

    it("replaces the @@ with the ticket and copies it, from normal mode", function()
      press({ "EXC", "<CR>", "<CR>" })
      assert.equal("see EXC-2768 now", vim.api.nvim_get_current_line())
      assert.same({ text = "EXC-2768", label = "ticket ID" }, copied)
    end)

    it("moves with Tab in either mode", function()
      press({ "<Tab>", "<CR>", "<S-Tab>", "<Tab>", "w" })
      assert.equal("see 01THERE now", vim.api.nvim_get_current_line())
    end)

    it("searches again after i", function()
      press({ "<CR>", "i", "EXC", "<CR>", "t" })
      assert.equal("see Track dispatch runs now", vim.api.nvim_get_current_line())
    end)

    it("puts a markdown link to the ticket", function()
      press({ "<Tab>", "<CR>", "m" })
      assert.equal("see [EXC-2768](https://linear.app/macintacos/issue/EXC-2768) now", vim.api.nvim_get_current_line())
    end)

    it("puts a criterion's reference from the criteria picker", function()
      press({ "<Tab>", "<CR>", "c", "<CR>", "j", "<CR>" })
      assert.equal("see linear:EXC-2768 criterion 01CRIT2 now", vim.api.nvim_get_current_line())
      assert.same({ text = "linear:EXC-2768 criterion 01CRIT2", label = "criterion reference" }, copied)
    end)

    it("goes back to the same task, in normal mode, from the criteria picker", function()
      press({ "<Tab>", "<CR>", "c", "<Esc>", "w" })
      assert.equal("see 01THERE now", vim.api.nvim_get_current_line())
    end)

    it("leaves the @@ when closed", function()
      press({ "<CR>", "q" })
      assert.equal("see @@ now", vim.api.nvim_get_current_line())
      assert.is_nil(copied)
    end)
  end)
end)
