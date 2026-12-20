local git = require("support.git")
local pack_updates = require("plugins.pack-updates")

describe("check", function()
  ---@type string
  local tmp
  ---@type vim.pack.PlugData[]
  local plugins
  local saved_get, saved_lockfile

  ---A plugin vim.pack reports, checked out at `head` unless `head` is nil (not installed).
  ---@param name string
  ---@param src string
  ---@param head string?
  ---@param version (string|vim.VersionRange)?
  ---@return vim.pack.PlugData
  local function plugin(name, src, head, version)
    local path = tmp .. "/pack/" .. name
    if head then
      vim.fn.mkdir(path .. "/.git", "p")
      vim.fn.writefile({ head }, path .. "/.git/HEAD")
    end
    return { spec = { name = name, src = src, version = version }, path = path, rev = head or "0", active = true }
  end

  ---@return boolean finished Whether the check finished within the timeout.
  local function finish()
    return (vim.wait(10000, function()
      return pack_updates.spinner_frame() == nil
    end))
  end

  before_each(function()
    tmp = vim.fn.tempname()
    local remote = tmp .. "/remote"
    vim.fn.mkdir(remote, "p")

    -- main and stable both move past `root`; the tag v1 marks main's tip.
    local root = git.init_repo("main", remote)
    git.git({ "branch", "stable" }, remote)
    vim.fn.writefile({ "main" }, remote .. "/file")
    local main = git.commit("main", remote)
    git.git({ "tag", "v1" }, remote)
    git.git({ "checkout", "-q", "stable" }, remote)
    vim.fn.writefile({ "stable" }, remote .. "/file")
    local stable = git.commit("stable", remote)
    git.git({ "checkout", "-q", "main" }, remote)

    local current = plugin("current", remote, main)
    -- The lockfile can lag the checkout; the checkout is what an update moves from.
    current.rev = root
    plugins = {
      plugin("behind", remote, root),
      current,
      plugin("pinned-behind", remote, root, "stable"),
      plugin("pinned-current", remote, stable, "stable"),
      plugin("tagged-behind", remote, root, "v1"),
      plugin("ranged", remote, root, vim.version.range("1.x")),
      plugin("missing", remote, nil),
      plugin("unreachable", tmp .. "/no-such-remote", root),
    }

    saved_get = vim.pack.get
    vim.pack.get = function(names, opts)
      assert(
        names == nil and opts and opts.info == false,
        "info = true would run git for every plugin on the main loop"
      )
      return vim.deepcopy(plugins)
    end
    saved_lockfile = vim.o.packlockfile
    vim.o.packlockfile = tmp .. "/nvim-pack-lock.json"
    vim.fn.mkdir(vim.fn.fnamemodify(pack_updates._cache_path, ":h"), "p")
  end)

  after_each(function()
    vim.pack.get = saved_get
    vim.o.packlockfile = saved_lockfile
    vim.fn.delete(pack_updates._cache_path)
    vim.fn.delete(tmp, "rf")
  end)

  it("counts the plugins whose remote ref moved past their checkout, spinning until done", function()
    pack_updates.check(true)
    assert.is_not_nil(pack_updates.spinner_frame())

    assert.is_true(finish())
    assert.equal(3, pack_updates.update_count())
  end)

  it("counts once, and reports nothing, when a forced re-check lands mid-check", function()
    local saved_notify, notified = vim.notify, {}
    vim.notify = function(msg)
      table.insert(notified, msg)
    end

    pack_updates.check(true)
    pack_updates.check(true)
    local finished = finish()
    vim.notify = saved_notify

    assert.is_true(finished)
    assert.equal(3, pack_updates.update_count())
    assert.same({}, notified)
  end)

  it("reports a failed check instead of caching its count", function()
    local saved_path, saved_notify = vim.env.PATH, vim.notify
    local notified = {}
    vim.notify = function(msg, level)
      table.insert(notified, { msg = msg, level = level })
    end
    -- Without git on PATH, vim.system raises instead of returning an exit code.
    vim.env.PATH = ""

    pack_updates.check(true)
    local finished = finish()
    vim.env.PATH, vim.notify = saved_path, saved_notify

    assert.is_true(finished)
    assert.equal(1, #notified)
    assert.equal(vim.log.levels.ERROR, notified[1].level)
    assert.equal(0, vim.fn.filereadable(pack_updates._cache_path))
  end)

  it("reuses a finished check's count instead of checking again", function()
    pack_updates.check(true)
    assert.is_true(finish())
    plugins = {}

    pack_updates.check()

    assert.is_nil(pack_updates.spinner_frame())
    assert.equal(3, pack_updates.update_count())
  end)
end)

describe("recheck_on_update", function()
  local checks, saved_check

  before_each(function()
    checks = {}
    saved_check = pack_updates.check
    pack_updates.check = function(force)
      table.insert(checks, force)
    end
    pack_updates.recheck_on_update()
  end)

  after_each(function()
    pack_updates.check = saved_check
  end)

  ---Emit the event vim.pack sends after checking out a plugin.
  ---@param name string
  local function update_plugin(name)
    local path = "/pack/opt/" .. name
    vim.api.nvim_exec_autocmds("PackChanged", {
      pattern = path,
      data = {
        active = true,
        kind = "update",
        path = path,
        spec = { name = name, src = "https://example.com/" .. name },
      },
    })
  end

  ---Emit the progress message vim.pack sends when a batch finishes.
  local function finish_batch()
    vim.api.nvim_echo(
      { { "Applying updates (2/2)" } },
      false,
      { kind = "progress", source = "vim.pack", title = "vim.pack", status = "success", percent = 100 }
    )
  end

  it("forces one re-check when a batch that updated plugins finishes", function()
    update_plugin("foo.nvim")
    update_plugin("bar.nvim")
    assert.same({}, checks)

    finish_batch()
    finish_batch()
    assert.same({ true }, checks)
  end)

  it("leaves the count alone when a batch only downloaded", function()
    finish_batch()
    assert.same({}, checks)
  end)
end)

describe("cache_is_valid", function()
  local saved_lockfile

  before_each(function()
    vim.fn.mkdir(vim.fn.fnamemodify(pack_updates._cache_path, ":h"), "p")
    saved_lockfile = vim.o.packlockfile
    vim.o.packlockfile = vim.fn.tempname()
  end)

  after_each(function()
    vim.fn.delete(pack_updates._cache_path)
    vim.fn.delete(vim.o.packlockfile)
    vim.o.packlockfile = saved_lockfile
  end)

  it("accepts a fresh cache object", function()
    vim.fn.writefile({ vim.json.encode({ checked_at = os.time(), count = 2 }) }, pack_updates._cache_path)
    local valid, cache = pack_updates._cache_is_valid()
    assert.is_true(valid)
    assert.equal(2, assert(cache).count)
  end)

  it("discards a cache written before the lockfile 'packlockfile' names last changed", function()
    vim.fn.writefile({ vim.json.encode({ checked_at = os.time() - 60, count = 2 }) }, pack_updates._cache_path)
    vim.fn.writefile({ "{}" }, vim.o.packlockfile)
    local valid = pack_updates._cache_is_valid()
    assert.is_false(valid)
  end)

  it("treats a cache file that does not decode to an object as absent", function()
    vim.fn.writefile({ "5" }, pack_updates._cache_path)
    local valid = pack_updates._cache_is_valid()
    assert.is_false(valid)
  end)

  it("treats a cache object without a numeric checked_at as absent", function()
    vim.fn.writefile({ "{}" }, pack_updates._cache_path)
    local valid = pack_updates._cache_is_valid()
    assert.is_false(valid)
  end)
end)
