local git = require("support.git")

local root = vim.fn.fnamemodify(assert(debug.getinfo(1, "S")).source:sub(2), ":p:h:h:h")

describe("mise run install", function()
  ---@type string
  local sandbox
  ---@type table<string, string>
  local env

  before_each(function()
    sandbox = vim.fn.tempname()
    for _, dir in ipairs({ "config/nvim", "data", "state", "cache", "remote/foo", "remote/gone" }) do
      vim.fn.mkdir(sandbox .. "/" .. dir, "p")
    end
    git.init_repo("main", sandbox .. "/remote/foo")
    git.init_repo("main", sandbox .. "/remote/gone")

    -- The task's `nvim` must be the one running the specs, and it must load the
    -- sandbox's config, lockfile and plugin directory, never the real ones.
    env = vim.fn.environ()
    env.PATH = vim.fs.dirname(vim.v.progpath) .. ":" .. env.PATH
    env.NVIM_APPNAME = nil
    env.XDG_CONFIG_HOME = sandbox .. "/config"
    env.XDG_DATA_HOME = sandbox .. "/data"
    env.XDG_STATE_HOME = sandbox .. "/state"
    env.XDG_CACHE_HOME = sandbox .. "/cache"
  end)

  after_each(function()
    vim.fn.delete(sandbox, "rf")
  end)

  ---Make the sandbox config add exactly `names`, each from its fixture remote.
  ---@param names string[]
  local function config_adds(names)
    local srcs = vim.tbl_map(function(name)
      return ("%q"):format(sandbox .. "/remote/" .. name)
    end, names)
    vim.fn.writefile(
      { ("vim.pack.add({ %s }, { confirm = false })"):format(table.concat(srcs, ", ")) },
      sandbox .. "/config/nvim/init.lua"
    )
  end

  ---@return vim.SystemCompleted
  local function task()
    return vim
      .system({ root .. "/.mise/tasks/install" }, { cwd = sandbox, env = env, clear_env = true, text = true })
      :wait(60000)
  end

  local function run_task()
    local result = task()
    assert.equal(0, result.code, result.stderr)
  end

  ---@return { plugins: table<string, { rev: string, src: string }> }
  local function read_lockfile()
    return vim.json.decode(table.concat(vim.fn.readfile(sandbox .. "/config/nvim/nvim-pack-lock.json"), "\n"))
  end

  ---@param name string
  ---@return string
  local function plugin_dir(name)
    return sandbox .. "/data/nvim/site/pack/core/opt/" .. name
  end

  it("checks every plugin out at the revision the lockfile pins", function()
    config_adds({ "foo" })
    run_task()
    -- A lockfile pulled from another machine pins a commit this one has not fetched.
    vim.fn.writefile({ "-- upstream" }, sandbox .. "/remote/foo/upstream.lua")
    local pinned = git.commit("upstream", sandbox .. "/remote/foo")
    vim.fn.writefile({ "-- newer" }, sandbox .. "/remote/foo/upstream.lua")
    git.commit("newer than the lockfile", sandbox .. "/remote/foo")
    local lock = read_lockfile()
    lock.plugins.foo.rev = pinned
    vim.fn.writefile({ vim.json.encode(lock) }, sandbox .. "/config/nvim/nvim-pack-lock.json")

    run_task()

    assert.equal(pinned, git.git({ "rev-parse", "HEAD" }, plugin_dir("foo")))
  end)

  it("deletes the plugins the config no longer adds, from disk and the lockfile", function()
    config_adds({ "foo", "gone" })
    run_task()
    config_adds({ "foo" })

    run_task()

    assert.equal(0, vim.fn.isdirectory(plugin_dir("gone")))
    assert.equal(1, vim.fn.isdirectory(plugin_dir("foo")))
    assert.same({ "foo" }, vim.tbl_keys(read_lockfile().plugins))
  end)

  ---Assert the task fails and leaves foo and gone installed and locked.
  local function assert_fails_keeping_plugins()
    assert.are_not.equal(0, task().code)
    assert.equal(1, vim.fn.isdirectory(plugin_dir("foo")))
    assert.equal(1, vim.fn.isdirectory(plugin_dir("gone")))
    local locked = vim.tbl_keys(read_lockfile().plugins)
    table.sort(locked)
    assert.same({ "foo", "gone" }, locked)
  end

  it("fails without deleting anything when the config raises before adding a plugin", function()
    config_adds({ "foo", "gone" })
    run_task()
    local init = sandbox .. "/config/nvim/init.lua"
    vim.fn.writefile(
      { ("vim.pack.add({ %q }, { confirm = false })"):format(sandbox .. "/remote/foo"), "error('boom')" },
      init
    )

    assert_fails_keeping_plugins()
  end)

  it("fails without deleting anything when the config has no init.lua", function()
    config_adds({ "foo", "gone" })
    run_task()
    vim.fn.delete(sandbox .. "/config/nvim/init.lua")

    assert_fails_keeping_plugins()
  end)
end)
