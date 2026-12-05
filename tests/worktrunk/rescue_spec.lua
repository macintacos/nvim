local git = require("support.git")
local rescue = require("plugins.worktrunk.rescue")

vim.opt.rtp:prepend(require("support.deps").path("snacks.nvim"))

---@param name string
---@return integer?
local function buf_named(name)
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    if vim.api.nvim_buf_get_name(buf) == name then
      return buf
    end
  end
end

---@param tab integer
---@return string[]
local function shown(tab)
  return vim.tbl_map(function(win)
    return vim.api.nvim_buf_get_name(vim.api.nvim_win_get_buf(win))
  end, vim.api.nvim_tabpage_list_wins(tab))
end

describe("worktrunk.rescue", function()
  ---@type string, string, string
  local tmp, primary, linked
  local notify
  ---@type string[]
  local messages

  before_each(function()
    tmp = vim.fn.resolve(vim.fn.tempname())
    primary, linked = tmp .. "/repo", tmp .. "/repo.feature"
    vim.fn.mkdir(primary .. "/sub", "p")
    git.init_repo("main", primary)
    vim.fn.writefile({ "one", "two", "three" }, primary .. "/kept.txt")
    vim.fn.writefile({ "nested" }, primary .. "/sub/nested.txt")
    git.commit("files", primary)
    git.git({ "worktree", "add", "-q", "-b", "feature", linked }, primary)

    notify, messages = vim.notify, {}
    vim.notify = function(msg)
      table.insert(messages, msg)
    end

    vim.cmd.cd(linked)
    rescue.setup()
    assert.is_true(vim.wait(5000, rescue._armed))
  end)

  after_each(function()
    vim.notify = notify
    vim.cmd("silent! tabonly | silent! only | silent! %bwipeout!")
    vim.cmd.cd("/")
    vim.fn.delete(tmp, "rf")
  end)

  ---Remove the linked worktree, then wait until Neovim has moved into the primary one.
  local function remove_linked()
    git.git({ "worktree", "remove", "--force", linked }, primary)
    assert.is_true(vim.wait(5000, function()
      return vim.fn.getcwd(-1, -1) == primary
    end))
  end

  it("moves into the primary worktree once the linked worktree under it is removed", function()
    remove_linked()

    assert.is_true(rescue.rescued())
  end)

  it("reopens an unmodified file at the primary worktree's copy in every window, keeping each cursor", function()
    vim.cmd.edit("kept.txt")
    vim.api.nvim_win_set_cursor(0, { 3, 0 })
    vim.cmd.split()
    vim.api.nvim_win_set_cursor(0, { 2, 0 })

    remove_linked()

    assert.are.same({ primary .. "/kept.txt", primary .. "/kept.txt" }, shown(0))
    assert.are.same({ { 2, 0 }, { 3, 0 } }, vim.tbl_map(vim.api.nvim_win_get_cursor, vim.api.nvim_tabpage_list_wins(0)))
    assert.is_nil(buf_named(linked .. "/kept.txt"))
  end)

  it("reopens an unmodified file no window shows at the primary worktree's copy", function()
    vim.cmd.badd("kept.txt")

    remove_linked()

    assert.is_nil(buf_named(linked .. "/kept.txt"))
    assert.is_true(vim.bo[assert(buf_named(primary .. "/kept.txt"))].buflisted)
  end)

  it("closes the buffer of a file the primary worktree lacks, keeping its window", function()
    vim.fn.writefile({ "new" }, linked .. "/new.txt")
    git.commit("new", linked)
    vim.cmd.edit("kept.txt")
    vim.cmd.vsplit("new.txt")

    remove_linked()

    assert.is_nil(buf_named(linked .. "/new.txt"))
    assert.are.same({ primary .. "/kept.txt", primary .. "/kept.txt" }, shown(0))
  end)

  it("leaves a modified buffer in the removed worktree and names it in the notification", function()
    vim.cmd.edit("sub/nested.txt")
    vim.api.nvim_buf_set_lines(0, 0, -1, false, { "unsaved" })

    remove_linked()

    assert.are.same({ linked .. "/sub/nested.txt" }, shown(0))
    assert.are.same({ "unsaved" }, vim.api.nvim_buf_get_lines(0, 0, -1, false))
    assert.is_true(vim.bo.modified)
    assert.matches("sub/nested.txt", messages[#messages], 1, true)
  end)

  it("leaves a buffer that isn't a file alone", function()
    local scratch = vim.api.nvim_create_buf(true, true)
    vim.api.nvim_buf_set_name(scratch, linked .. "/kept.txt")

    remove_linked()

    assert.are.equal(linked .. "/kept.txt", vim.api.nvim_buf_get_name(scratch))
  end)

  it("moves a window-local directory in the removed worktree to the primary worktree", function()
    vim.cmd.split()
    vim.cmd.lcd("sub")
    local win = vim.api.nvim_get_current_win()
    vim.cmd.wincmd("p")

    remove_linked()

    assert.are.equal(primary .. "/sub", vim.fn.getcwd(win))
  end)

  it("moves a tab-local directory in the removed worktree to the primary worktree", function()
    vim.cmd.tabnew()
    vim.cmd.tcd("sub")
    local tab = vim.api.nvim_tabpage_get_number(0)
    vim.cmd.tabprevious()

    remove_linked()

    assert.are.equal(primary .. "/sub", vim.fn.getcwd(-1, tab))
  end)

  it("keeps a window-local directory outside the removed worktree when its tab's directory moves", function()
    vim.cmd.tabnew()
    vim.cmd.tcd("sub")
    vim.cmd.lcd(tmp)
    local win, tab = vim.api.nvim_get_current_win(), vim.api.nvim_tabpage_get_number(0)
    vim.cmd.tabprevious()

    remove_linked()

    assert.are.equal(tmp, vim.fn.getcwd(win, tab))
  end)
end)
