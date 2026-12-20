local install = require("plugins.pack-pr.install")

describe("pack-pr install._update_cmd", function()
  it("runs a headless, ShaDa-less nvim booted from root that force-updates the plugin and quits", function()
    assert.same({
      vim.v.progpath,
      "--headless",
      "-i",
      "NONE",
      "-u",
      "/wt/init.lua",
      '+lua vim.pack.update({ "x.nvim" }, { force = true })',
      "+qa!",
    }, install._update_cmd("x.nvim", "/wt"))
  end)
end)

describe("pack-pr install._verify_cmd", function()
  it("compares HEAD with the PR branch on origin", function()
    assert.same({ "git", "-C", "/p", "rev-parse", "HEAD", "origin/feat/x" }, install._verify_cmd("/p", "feat/x"))
  end)

  it("compares HEAD with origin/HEAD for the default branch", function()
    assert.same({ "git", "-C", "/p", "rev-parse", "HEAD", "origin/HEAD" }, install._verify_cmd("/p", nil))
  end)
end)

describe("pack-pr install._verified", function()
  it("accepts two equal SHAs from a successful run", function()
    assert.is_true(install._verified({ code = 0, stdout = "abc\nabc\n" }))
  end)

  it("rejects unequal SHAs", function()
    assert.is_false(install._verified({ code = 0, stdout = "abc\ndef\n" }))
  end)

  it("rejects a non-zero exit", function()
    assert.is_false(install._verified({ code = 128, stdout = "abc\nabc\n" }))
  end)

  it("rejects empty stdout", function()
    assert.is_false(install._verified({ code = 0, stdout = "" }))
  end)
end)

describe("pack-pr install.run", function()
  ---@type pack-pr.Repo
  local entry =
    { repo = "o/x.nvim", src = "https://github.com/o/x.nvim", name = "x.nvim", spec_file = "plugin/x.lua", path = "/p" }

  after_each(function()
    install._reset()
  end)

  ---Run `install.run` for `entry` in a task and return its verdict.
  ---@param branch string?
  local function run(branch)
    return vim.async.run(install.run, entry, branch, "/wt"):wait()
  end

  it("updates, then verifies at entry.path, and reports the verdict", function()
    local calls = {}
    install._set_runner(function(cmd, cb)
      calls[#calls + 1] = cmd
      cb({ code = 0, stdout = "abc\nabc\n" })
    end)
    local ok = run("feat")
    assert.same(install._update_cmd("x.nvim", "/wt"), calls[1])
    assert.same(install._verify_cmd("/p", "feat"), calls[2])
    assert.is_true(ok)
  end)

  local function run_with(res, branch)
    install._set_runner(function(_, cb)
      cb(res)
    end)
    return run(branch)
  end

  it("points at the vim.pack log when HEAD did not reach the target", function()
    local ok, reason = run_with({ code = 0, stdout = "abc\ndef\n" }, nil)
    assert.is_false(ok)
    assert.equal("see " .. vim.fs.joinpath(vim.fn.stdpath("log") --[[@as string]], "nvim-pack.log"), reason)
  end)

  it("names the missing branch when origin lacks it", function()
    local ok, reason = run_with({ code = 128, stdout = "abc\n" }, "patch-1")
    assert.is_false(ok)
    assert.equal("origin/patch-1 not found (fork PR?)", reason)
  end)

  it("names origin/HEAD when the default branch cannot be resolved", function()
    local _, reason = run_with({ code = 128, stdout = "abc\n" }, nil)
    assert.equal("origin/HEAD not found", reason)
  end)
end)
