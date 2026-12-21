vim.opt.rtp:prepend(require("support.deps").path("mini.pick"))
require("mini.pick").setup()
require("plugins.mini-pickers.keys").install()

local preview = require("plugins.mini-pickers.preview")
preview.setup()

---Every float except the picker's own window and the filename labels incline
---draws over floats, which the test environment loads from the repo's `plugin/`.
---@return integer[]
local function side_floats()
  local state = MiniPick.get_picker_state()
  local main = state and state.windows.main
  return vim.tbl_filter(function(win)
    local buf = vim.api.nvim_win_get_buf(win)
    return win ~= main and vim.api.nvim_win_get_config(win).relative ~= "" and vim.bo[buf].filetype ~= "incline"
  end, vim.api.nvim_list_wins())
end

---@param opts table Options for `MiniPick.start`.
---@param steps fun()[]
local function drive(opts, steps)
  require("support.pick").drive(function()
    MiniPick.start(opts)
  end, steps)
end

---Write a file of numbered lines, e.g. "a1", "a2", …
---@param dir string
---@param name string
---@param n integer
---@return string path
local function numbered_file(dir, name, n)
  local lines = {}
  for i = 1, n do
    lines[i] = name .. i
  end
  local path = vim.fs.joinpath(dir, name .. ".txt")
  vim.fn.writefile(lines, path)
  return path
end

describe("mini-pickers.preview", function()
  describe("_layout", function()
    it("splits a wide editor so both floats and their borders fill its width", function()
      local layout = preview._layout(200, 46)
      local beside = assert(layout.beside)
      assert.is_true(layout.list.width < beside)
      assert.equal(200, layout.list.width + beside + 4)
      assert.is_nil(layout.list.height)
    end)

    it("stacks a narrow editor's preview above the list, both fitting its height", function()
      local layout = preview._layout(preview.MIN_COLUMNS - 1, 46)
      local list_height, above = assert(layout.list.height), assert(layout.above)
      assert.equal(preview.MIN_COLUMNS - 1, layout.list.width)
      assert.is_true(list_height < above)
      assert.is_true(list_height + above + 4 <= 46)
    end)

    it("gives an editor too short for a stack the whole list, with no preview", function()
      assert.same({ list = { width = preview.MIN_COLUMNS - 1 } }, preview._layout(preview.MIN_COLUMNS - 1, 5))
    end)
  end)

  describe("_float_config", function()
    it("sits right of the list's border, level with it", function()
      local list = { anchor = "SW", row = 40, col = 0, width = 80, height = 24, border = "single", zindex = 251 }
      local config = preview._float_config(list, { beside = 116 })
      assert.equal(82, config.col)
      assert.equal(116, config.width)
      assert.equal(40, config.row)
      assert.equal(24, config.height)
      assert.equal("SW", config.anchor)
    end)

    it("sits on top of the list's border, as wide as it", function()
      local list = { anchor = "SW", row = 40, col = 0, width = 117, height = 16, border = "single", zindex = 251 }
      local config = preview._float_config(list, { above = 20 })
      assert.equal(22, config.row)
      assert.equal(20, config.height)
      assert.equal(0, config.col)
      assert.equal(117, config.width)
      assert.equal("SW", config.anchor)
    end)

    it("carries a footer on the right of its bottom border when given one", function()
      local list = { anchor = "SW", row = 40, col = 0, width = 80, height = 24, border = "single", zindex = 251 }
      local footer = { { "k", "MiniPickBorderText" } }
      local config = preview._float_config(list, { beside = 116 }, footer)
      assert.same(footer, config.footer)
      assert.equal("right", config.footer_pos)
      local bare = preview._float_config(list, { beside = 116 })
      assert.is_nil(bare.footer)
      assert.is_nil(bare.footer_pos)
    end)
  end)

  describe("in a running picker", function()
    ---@type string
    local dir
    local columns

    before_each(function()
      dir = vim.fn.tempname()
      vim.fn.mkdir(dir, "p")
      columns = vim.o.columns
      vim.o.columns = 200
    end)

    after_each(function()
      vim.o.columns = columns
      vim.fn.delete(dir, "rf")
    end)

    it("follows the current item as it moves", function()
      local a, b = numbered_file(dir, "a", 3), numbered_file(dir, "b", 3)
      local seen = {}
      drive({ source = { items = { a, b } }, window = preview.window() }, {
        function()
          local floats = side_floats()
          seen.count = #floats
          local win = assert(floats[1])
          seen.first = vim.api.nvim_buf_get_lines(vim.api.nvim_win_get_buf(win), 0, 1, false)[1]
          vim.api.nvim_input("<C-n>")
        end,
        function()
          local win = assert(side_floats()[1])
          seen.second = vim.api.nvim_buf_get_lines(vim.api.nvim_win_get_buf(win), 0, 1, false)[1]
        end,
      })

      assert.equal(1, seen.count)
      assert.equal("a1", seen.first)
      assert.equal("b1", seen.second)
      assert.same({}, side_floats())
    end)

    it("puts the cursor on an item's line", function()
      local path = numbered_file(dir, "c", 200)
      local line
      drive({ source = { items = { { text = "c", path = path, lnum = 120 } } }, window = preview.window() }, {
        function()
          local win = assert(side_floats()[1])
          line = vim.api.nvim_win_get_cursor(win)[1]
        end,
      })

      assert.equal(120, line)
    end)

    it("draws the footer it was opened with on the preview's bottom border", function()
      local footer
      drive({
        source = { items = { numbered_file(dir, "e", 1) } },
        window = preview.window({ footer = { { "keys", "Comment" } } }),
      }, {
        function()
          local win = side_floats()[1]
          footer = win and vim.api.nvim_win_get_config(win).footer
        end,
      })

      assert.same({ { "keys", "Comment" } }, footer)
    end)

    it("draws a footer function's keys for the float's width, again on refit", function()
      local keys = "first"
      local seen = {}
      ---@param win integer
      ---@return string
      local function footer_text(win)
        local footer = vim.api.nvim_win_get_config(win).footer --[[@as [string, string][] ]]
        return assert(footer[1])[1]
      end
      drive({
        source = { items = { numbered_file(dir, "f", 1) } },
        window = preview.window({
          footer = function(width)
            return { { keys .. " " .. width, "Comment" } }
          end,
        }),
      }, {
        function()
          local win = assert(side_floats()[1])
          seen.first = footer_text(win)
          keys = "second"
          preview.refit()
          seen.second = footer_text(win)
          seen.width = vim.api.nvim_win_get_width(win)
        end,
      })

      assert.equal("first " .. seen.width, seen.first)
      assert.equal("second " .. seen.width, seen.second)
    end)

    it("scrolls the float a line at a time", function()
      local top
      drive({ source = { items = { numbered_file(dir, "g", 200) } }, window = preview.window() }, {
        function()
          preview.scroll(3)
          preview.scroll(-1)
          local win = assert(side_floats()[1])
          top = vim.api.nvim_win_call(win, function()
            return vim.fn.line("w0")
          end)
        end,
      })

      assert.equal(3, top)
    end)

    it("leaves pickers that did not opt in alone", function()
      local count
      drive({ source = { items = { numbered_file(dir, "d", 1) } } }, {
        function()
          count = #side_floats()
        end,
      })

      assert.equal(0, count)
    end)

    it("stacks the preview on the list in an editor too narrow for one beside it", function()
      vim.o.columns = preview.MIN_COLUMNS - 1
      ---@type mini-pickers.preview.Placement
      local list
      ---@type mini-pickers.preview.Placement?
      local float
      drive({ source = { items = { numbered_file(dir, "e", 1) } }, window = preview.window() }, {
        function()
          local floats = side_floats()
          local main = assert(MiniPick.get_picker_state()).windows.main
          list = vim.api.nvim_win_get_config(main) --[[@as mini-pickers.preview.Placement]]
          float = floats[1] and vim.api.nvim_win_get_config(floats[1]) --[[@as mini-pickers.preview.Placement]]
        end,
      })

      local placed = assert(float, "no side preview opened in a stacked editor")
      assert.equal(list.row - list.height - 2, placed.row)
      assert.is_true(placed.row - placed.height - 2 >= 0)
      assert.equal(list.width, placed.width)
    end)
  end)
end)
