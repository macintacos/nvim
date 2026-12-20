vim.opt.rtp:prepend(require("support.deps").path("mini.pick"))
require("mini.pick").setup()

local picker = require("plugins.pack-pr.picker")

describe("pack-pr picker._build_items", function()
  local repos = {
    { repo = "o/a", src = "https://github.com/o/a", name = "a", spec_file = "plugin/a.lua", path = "/p" },
  }

  it("builds a PR item plus a reset sentinel per repo", function()
    local prlist = { { repo = "o/a", number = 7, title = "T", branch = "feat", author = "me", url = "u" } }
    local items = picker._build_items(prlist, repos)
    assert.equal(2, #items)
    local pr_item, reset_item = assert(items[1]), assert(items[2])
    assert.equal("pr", pr_item.kind)
    assert.equal("feat", pr_item.branch)
    assert.equal(repos[1], pr_item.entry)
    assert.equal("reset", reset_item.kind)
    assert.is_nil(reset_item.branch)
    assert.equal(repos[1], reset_item.entry)
  end)

  it("skips PRs whose repo is not in the registry", function()
    local prlist = { { repo = "x/y", number = 1, title = "t", branch = "b", author = "a", url = "u" } }
    local items = picker._build_items(prlist, repos)
    assert.equal(1, #items)
    assert.equal("reset", assert(items[1]).kind)
  end)
end)

describe("pack-pr picker._row", function()
  local repos = {
    { repo = "o/a", src = "https://github.com/o/a", name = "a.nvim", spec_file = "plugin/a.lua", path = "/p" },
    {
      repo = "o/longer",
      src = "https://github.com/o/longer",
      name = "longer.nvim",
      spec_file = "plugin/longer.lua",
      path = "/p",
    },
  }
  local prlist = {
    { repo = "o/a", number = 7, title = "Short title", branch = "feat", author = "me", url = "u" },
    { repo = "o/longer", number = 123, title = "Another one", branch = "fix-it", author = "me", url = "u" },
  }

  local function rows(items, width)
    local columns = picker._columns(items, width)
    return vim.tbl_map(function(item)
      return picker._row(item, columns)
    end, items)
  end

  local function cells_before(text, byte)
    return vim.fn.strdisplaywidth(text:sub(1, byte - 1))
  end

  it("right-aligns PR numbers", function()
    local r = rows(picker._build_items(prlist, repos), 80)
    local _, end7 = r[1].text:find("#7", 1, true)
    local _, end123 = r[2].text:find("#123", 1, true)
    assert.equal(cells_before(r[1].text, end7 + 1), cells_before(r[2].text, end123 + 1))
  end)

  it("starts every row's title at the same column", function()
    local r = rows(picker._build_items(prlist, repos), 80)
    -- A reset row leaves the number cell blank, so its label is the first text
    -- after the plugin name.
    local function label(text, name)
      local _, name_end = text:find("%S+", (text:find(name, 1, true)))
      return text:find("%S", name_end + 1)
    end
    local starts = {
      cells_before(r[1].text, r[1].text:find("Short title", 1, true)),
      cells_before(r[2].text, r[2].text:find("Another one", 1, true)),
      cells_before(r[3].text, label(r[3].text, "a")),
      cells_before(r[4].text, label(r[4].text, "longer")),
    }
    assert.same({ starts[1], starts[1], starts[1], starts[1] }, starts)
  end)

  it("clips a long title and branch so the row fits the window", function()
    local long = {
      { repo = "o/a", number = 7, title = ("word "):rep(20), branch = ("branch-"):rep(8), author = "me", url = "u" },
    }
    local row = rows(picker._build_items(long, repos), 60)[1]
    assert.is_true(vim.fn.strdisplaywidth(row.text) + 2 + vim.fn.strdisplaywidth(row.branch) <= 60)
    assert.equal("…", vim.fn.strcharpart(row.text, vim.fn.strchars(row.text) - 1))
  end)
end)

describe("pack-pr picker._apply (integration)", function()
  local install = require("plugins.pack-pr.install")
  ---@type string
  local tmp
  ---@type table
  local saved
  ---@type { msg: string, level: integer? }[]
  local notified
  ---@type (fun())?
  local during_install
  local installed, confirmed, cmds, install_succeeds, restart_answer, writes

  local function entry()
    return { repo = "o/a", src = "https://github.com/o/a", name = "a", spec_file = tmp, path = "/p" }
  end

  local function read()
    return table.concat(vim.fn.readfile(tmp), "\n")
  end

  ---@param e pack-pr.Repo
  ---@param branch string?
  local function apply(e, branch)
    vim.async.run(picker._apply, e, branch):wait()
  end

  before_each(function()
    tmp = vim.fn.tempname() .. ".lua"
    saved = {
      run = install.run,
      confirm = vim.fn.confirm,
      cmd = vim.cmd,
      notify = vim.notify,
      writefile = vim.fn.writefile,
    }
    notified, installed, confirmed, cmds, writes, during_install = {}, nil, false, {}, 0, nil
    install_succeeds, restart_answer = true, 1
    install.run = function(e, branch)
      installed = { name = e.name, branch = branch }
      -- Each test assigns this after before_each has built the closure.
      ---@cast during_install (fun())?
      if during_install then
        during_install()
      end
      return install_succeeds, not install_succeeds and "boom" or nil
    end
    vim.fn.writefile = function(...)
      writes = writes + 1
      return saved.writefile(...)
    end
    vim.fn.confirm = function()
      confirmed = true
      return restart_answer
    end
    -- vim.cmd is callable at runtime through a metatable; its stub types it as a table of command shortcuts.
    ---@diagnostic disable-next-line: assign-type-mismatch
    vim.cmd = function(c)
      cmds[#cmds + 1] = c
    end
    vim.notify = function(msg, level)
      notified[#notified + 1] = { msg = msg, level = level }
    end
  end)

  after_each(function()
    install.run = saved.run
    vim.fn.confirm = saved.confirm
    vim.cmd = saved.cmd
    vim.notify = saved.notify
    vim.fn.writefile = saved.writefile
    vim.fn.delete(tmp)
  end)

  it("rewrites a bare spec to the PR branch, installs it, and restarts on Yes", function()
    vim.fn.writefile({ "-- header", 'vim.pack.add({ "https://github.com/o/a" })' }, tmp)
    apply(entry(), "my-branch")
    assert.is_truthy(read():find('{ src = "https://github.com/o/a", version = "my-branch" }', 1, true))
    assert.same({ name = "a", branch = "my-branch" }, installed)
    assert.same({ "restart +confirm\\ qall" }, cmds)
  end)

  it("leaves Neovim running and says so when the restart is declined", function()
    vim.fn.writefile({ 'vim.pack.add({ "https://github.com/o/a" })' }, tmp)
    restart_answer = 2
    apply(entry(), "b")
    assert.same({}, cmds)
    assert.equal(2, #notified)
    assert.is_truthy(assert(notified[2]).msg:find("restart to load", 1, true))
  end)

  it("restores the spec file and offers no restart when the install fails", function()
    local original = { 'vim.pack.add({ "https://github.com/o/a" })' }
    vim.fn.writefile(original, tmp)
    install_succeeds = false
    apply(entry(), "b")
    assert.equal(original[1], read())
    assert.is_false(confirmed)
    assert.same({}, cmds)
    assert.same({ msg = "pack-pr: a did not reach b: boom", level = vim.log.levels.ERROR }, notified[#notified])
  end)

  it("keeps a spec edit made during a failing install", function()
    vim.fn.writefile({ 'vim.pack.add({ "https://github.com/o/a" })' }, tmp)
    install_succeeds = false
    during_install = function()
      saved.writefile({ "-- edited" }, tmp)
    end
    apply(entry(), "b")
    assert.equal("-- edited", read())
  end)

  it("resets a table-form spec to the default branch and restarts on Yes", function()
    vim.fn.writefile({ 'vim.pack.add({ { src = "https://github.com/o/a", version = "old" } })' }, tmp)
    apply(entry(), nil)
    assert.is_truthy(read():find('vim.pack.add({ "https://github.com/o/a" })', 1, true))
    assert.same({ name = "a" }, installed)
    assert.same({ "restart +confirm\\ qall" }, cmds)
  end)

  it("installs without touching a spec that already names the target, even when the install fails", function()
    vim.fn.writefile({ 'vim.pack.add({ "https://github.com/o/a" })' }, tmp)
    writes = 0
    install_succeeds = false
    apply(entry(), nil)
    assert.same({ name = "a" }, installed)
    assert.equal(0, writes)
  end)

  it("warns and does not install when the src is absent from the spec file", function()
    vim.fn.writefile({ 'vim.pack.add({ "https://github.com/other/repo" })' }, tmp)
    local e = entry()
    e.src = "https://github.com/not/here"
    apply(e, "b")
    assert.is_truthy(assert(notified[1]).msg:find("no spec"))
    assert.is_nil(installed)
  end)

  it("aborts with an error when the spec file is missing", function()
    local e = entry()
    e.spec_file = "/no/such/pack-pr-test-dir/file.lua"
    apply(e, "b")
    assert.is_nil(installed)
    assert.is_truthy(assert(notified[1]).msg:find("not found"))
  end)
end)

describe("pack-pr picker.open", function()
  local install = require("plugins.pack-pr.install")
  local prs = require("plugins.pack-pr.prs")
  ---@type string
  local tmp
  ---@type table
  local saved
  ---@type boolean
  local asked

  before_each(function()
    tmp = vim.fn.tempname() .. ".lua"
    vim.fn.writefile({ 'vim.pack.add({ "https://github.com/o/a" })' }, tmp)
    saved = { executable = vim.fn.executable, confirm = vim.fn.confirm, notify = vim.notify }
    asked = false
    vim.fn.executable = function(name)
      return name == "gh" and 1 or saved.executable(name)
    end
    vim.fn.confirm = function()
      asked = true
      return 2
    end
    vim.notify = function() end
    prs._set_runner(function(_, cb)
      cb({ code = 0, stdout = "[]", stderr = "" })
    end)
    -- Answers on a later tick, as a spawned process does.
    install._set_runner(function(_, cb)
      vim.schedule(function()
        cb({ code = 0, stdout = "abc\nabc\n" })
      end)
    end)
  end)

  after_each(function()
    vim.fn.executable, vim.fn.confirm, vim.notify = saved.executable, saved.confirm, saved.notify
    prs._reset()
    install._reset()
    vim.fn.delete(tmp)
  end)

  it("installs the chosen row after the picker closes, then offers the restart", function()
    local repos = { { repo = "o/a", src = "https://github.com/o/a", name = "a", spec_file = tmp, path = "/p" } }
    require("support.pick").drive(function()
      picker.open(repos)
    end, {
      function()
        vim.api.nvim_input("<CR>")
      end,
    })

    assert.is_true(vim.wait(2000, function()
      return asked
    end))
  end)
end)

describe("pack-pr picker._apply (headless install)", function()
  local git = require("support.git")
  -- What the config's init.lua does first: load its own checkout in place of
  -- stdpath("config"), and lock plugins beside itself.
  local INIT = [[
local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h")
local config = vim.fn.stdpath("config")
vim.opt.rtp:remove(config)
vim.opt.rtp:remove(config .. "/after")
vim.opt.rtp:prepend(root)
vim.opt.rtp:append(root .. "/after")
vim.go.packlockfile = root .. "/nvim-pack-lock.json"]]
  ---@type string, string, string, string, string, string
  local sandbox, src, bare, feat, main, worktree
  ---@type table
  local saved

  ---@param path string
  ---@return string
  local function read(path)
    return table.concat(vim.fn.readfile(path), "\n")
  end

  ---Write a config at `dir` whose plugin/x.lua adds the sandbox plugin on its default branch.
  ---@param dir string
  local function config(dir)
    vim.fn.mkdir(dir .. "/plugin", "p")
    vim.fn.writefile(vim.split(INIT, "\n"), dir .. "/init.lua")
    vim.fn.writefile({ bare }, dir .. "/plugin/x.lua")
  end

  before_each(function()
    sandbox = vim.fn.tempname()
    local remote = sandbox .. "/remote/x.nvim"
    vim.fn.mkdir(remote, "p")
    git.init_repo("main", remote)
    git.git({ "checkout", "-q", "-b", "feat" }, remote)
    vim.fn.writefile({ "feat" }, remote .. "/feat.txt")
    feat = git.commit("feat", remote)
    git.git({ "checkout", "-q", "main" }, remote)
    src = "file://" .. remote
    -- confirm = false: the headless install's first add of the plugin has nobody to ask.
    bare = ("vim.pack.add({ %q }, { confirm = false })"):format(src)

    -- The main checkout is stdpath("config"), as ~/.config/nvim is.
    main = sandbox .. "/xdg/nvim"
    worktree = sandbox .. "/worktree"
    config(main)
    config(worktree)

    saved = {
      config_home = vim.env.XDG_CONFIG_HOME,
      data_home = vim.env.XDG_DATA_HOME,
      packlockfile = vim.go.packlockfile,
      confirm = vim.fn.confirm,
      notify = vim.notify,
    }
    vim.env.XDG_CONFIG_HOME = sandbox .. "/xdg"
    vim.env.XDG_DATA_HOME = sandbox .. "/data"
    vim.fn.confirm = function()
      return 2
    end
    vim.notify = function() end
  end)

  after_each(function()
    vim.env.XDG_CONFIG_HOME, vim.env.XDG_DATA_HOME = saved.config_home, saved.data_home
    vim.go.packlockfile = saved.packlockfile
    vim.fn.confirm, vim.notify = saved.confirm, saved.notify
    vim.fn.delete(sandbox, "rf")
  end)

  ---Choose x.nvim's feat branch in a Neovim whose init.lua is `root`'s.
  ---@param root string
  local function choose_feat(root)
    vim.go.packlockfile = root .. "/nvim-pack-lock.json"
    local entry = {
      repo = "o/x.nvim",
      src = src,
      name = "x.nvim",
      spec_file = "plugin/x.lua",
      path = sandbox .. "/data/nvim/site/pack/core/opt/x.nvim",
    }
    vim.async.run(picker._apply, entry, "feat"):wait(30000)
  end

  ---Assert that the feat branch is tracked and locked in `booted`'s config, and `other`'s is untouched.
  ---@param booted string
  ---@param other string
  local function assert_switched(booted, other)
    assert.is_truthy(read(booted .. "/plugin/x.lua"):find('version = "feat"', 1, true))
    assert.equal(feat, vim.json.decode(read(booted .. "/nvim-pack-lock.json")).plugins["x.nvim"].rev)
    assert.equal(bare, read(other .. "/plugin/x.lua"))
    assert.equal(0, vim.fn.filereadable(other .. "/nvim-pack-lock.json"))
  end

  it("switches the worktree's config when Neovim booted from a worktree", function()
    choose_feat(worktree)
    assert_switched(worktree, main)
  end)

  it("switches stdpath('config') when Neovim booted from it", function()
    choose_feat(main)
    assert_switched(main, worktree)
  end)
end)
