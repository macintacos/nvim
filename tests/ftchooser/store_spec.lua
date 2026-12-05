local store = require("plugins.ftchooser.store")

describe("ftchooser.store", function()
  ---@type string
  local dir
  ---@type string
  local file

  before_each(function()
    dir = vim.fn.tempname()
    vim.fn.mkdir(dir, "p")
    file = dir .. "/ftchooser.json"
  end)

  after_each(function()
    vim.fn.setfperm(dir, "rwxr-xr-x")
    vim.fn.delete(dir, "rf")
  end)

  it("returns an empty table when the store file is missing", function()
    assert.same({}, store.load(file))
  end)

  it("round-trips a remembered filetype through disk", function()
    store.set(file, "/proj/keymap.json", "jsonc")
    -- get() re-reads from disk, proving the value survives a fresh load
    -- (the "persists across restarts" guarantee).
    assert.equal("jsonc", store.get(file, "/proj/keymap.json"))
  end)

  it("keeps multiple entries and overwrites by key", function()
    store.set(file, "/a.json", "jsonc")
    store.set(file, "/b.yaml", "yaml")
    store.set(file, "/a.json", "json5")
    assert.equal("json5", store.get(file, "/a.json"))
    assert.equal("yaml", store.get(file, "/b.yaml"))
  end)

  it("returns nil for an unknown key", function()
    store.set(file, "/a.json", "jsonc")
    assert.is_nil(store.get(file, "/missing"))
  end)

  it("creates the directory the store file sits in", function()
    local nested = dir .. "/nested/ftchooser.json"

    assert.is_true(store.set(nested, "/a.json", "jsonc"))
    assert.equal("jsonc", store.get(nested, "/a.json"))
  end)

  it("reports a filetype it could not write", function()
    vim.fn.setfperm(dir, "r-xr-xr-x")

    assert.is_false(store.set(file, "/a.json", "jsonc"))
  end)

  it("keeps the remembered filetypes when a write fails", function()
    store.set(file, "/a.json", "jsonc")
    vim.fn.setfperm(dir, "r-xr-xr-x")

    store.set(file, "/a.json", "json5")

    assert.equal("jsonc", store.get(file, "/a.json"))
  end)
end)
