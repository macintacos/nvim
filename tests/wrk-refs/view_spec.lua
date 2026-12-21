local view = require("plugins.wrk-refs.view")

---@param fields table
---@return wrk-refs.Task
local function task(fields)
  return vim.tbl_extend("keep", fields, {
    id = "01MABKC218JJ3CWCMQJ7X2G1BH",
    goal = "Track dispatch runs by parent session",
    state = "done",
    phase = "planning",
  }) --[[@as wrk-refs.Task]]
end

---The text of `lines`, one string per line.
---@param out wrk-refs.Lines
---@return string
local function text(out)
  return table.concat(out.lines, "\n")
end

describe("wrk-refs.view", function()
  describe("ticket", function()
    it("drops the tracker's prefix from the key", function()
      assert.equal("EXC-2768", view.ticket(task({ key = "linear:EXC-2768" })))
      assert.equal("SERVER-1234", view.ticket(task({ key = "jira:SERVER-1234" })))
    end)

    it("is nil for a task with no key", function()
      assert.is_nil(view.ticket(task({})))
    end)
  end)

  describe("values", function()
    it("gives each key's text for a keyed task", function()
      local t = task({ key = "linear:EXC-2768", url = "https://linear.app/macintacos/issue/EXC-2768" })
      local values = view.values(t)
      assert.same({ text = "EXC-2768", label = "ticket ID" }, values["<CR>"])
      assert.same({ text = "Track dispatch runs by parent session", label = "title" }, values.t)
      assert.same({ text = "01MABKC218JJ3CWCMQJ7X2G1BH", label = "wrk ID" }, values.w)
      assert.same({ text = "https://linear.app/macintacos/issue/EXC-2768", label = "ticket URL" }, values.u)
      assert.same(
        { text = "[EXC-2768](https://linear.app/macintacos/issue/EXC-2768)", label = "markdown link" },
        values.m
      )
    end)

    it("falls back to the wrk ID on enter, and has no URL, for a task with no key", function()
      local values = view.values(task({}))
      assert.same({ text = "01MABKC218JJ3CWCMQJ7X2G1BH", label = "wrk ID" }, values["<CR>"])
      assert.is_nil(values.u)
      assert.is_nil(values.m)
    end)
  end)

  describe("criterion_ref", function()
    it("names the task as wrk show takes it, then the criterion's ID", function()
      local criterion = { id = "01MABMDY7ANDXQ2T63WA6YE3X5", body = "records the parent session", met = true }
      assert.equal(
        "linear:EXC-2768 criterion 01MABMDY7ANDXQ2T63WA6YE3X5",
        view.criterion_ref(task({ key = "linear:EXC-2768" }), criterion)
      )
      assert.equal(
        "01MABKC218JJ3CWCMQJ7X2G1BH criterion 01MABMDY7ANDXQ2T63WA6YE3X5",
        view.criterion_ref(task({}), criterion)
      )
    end)
  end)

  describe("rows", function()
    it("lists this repo's tasks first, the ticket column padded to the widest", function()
      local here = { task({ key = "linear:EXC-1", goal = "short" }) }
      local other = { task({ key = "jira:SERVER-1234", goal = "long", repo = "github.com/x/server" }) }
      local rows = view.rows(here, other)
      assert.equal(2, #rows)
      local first, second = assert(rows[1]), assert(rows[2])
      assert.equal("EXC-1        short", first.text)
      assert.equal("here", first.group)
      assert.equal("SERVER-1234  long", second.text)
      assert.equal("other", second.group)
    end)

    it("leaves the ticket column blank for a task with no key", function()
      local rows = view.rows({ task({ key = "linear:EXC-1" }), task({ goal = "no key" }) }, {})
      assert.equal("       no key", assert(rows[2]).text)
    end)
  end)

  describe("state", function()
    it("gives each state wrk's icon and a diagnostic color", function()
      local done, parked = view.state("done"), view.state("parked")
      assert.equal("DiagnosticOk", done.hl)
      assert.equal("DiagnosticWarn", parked.hl)
      assert.are_not.equal(done.icon, parked.icon)
    end)
  end)

  describe("preview", function()
    local keyed = task({
      key = "linear:EXC-2768",
      phase = "merged",
      pr = "https://github.com/macintacos/dotfiles/pull/483",
      repo = "github.com/macintacos/dotfiles",
      branch = "EXC-2768/track-dispatch-runs",
      focus = "acceptance gate",
    })

    it("shows what find gave while the rest loads", function()
      local out = text(view.preview(keyed, nil, 60))
      assert.matches("Track dispatch runs by parent session", out, 1, true)
      assert.matches("done · merged · PR #483", out, 1, true)
      assert.matches("EXC-2768 · 01MABKC218JJ3CWCMQJ7X2G1BH", out, 1, true)
      assert.matches("dotfiles · EXC-2768/track-dispatch-runs", out, 1, true)
      assert.matches("acceptance gate", out, 1, true)
      assert.is_nil(out:find("Criteria", 1, true))
    end)

    it("leaves out the phase while the task is planning", function()
      local out = text(view.preview(task({}), nil, 60))
      assert.matches("done\n", out, 1, true)
    end)

    it("adds the criteria, refs, relations and comments show gave", function()
      local detail = {
        criteria = {
          { id = "C1", body = "records the parent session", met = true },
          { id = "C2", body = "documents the ledger", met = false },
        },
        refs = { { ref = "linear:EXC-2773" }, { ref = "jira:SERVER-9" } },
        relations = {
          { kind = "lands-with", other = "01X", other_key = "linear:EXC-2772", other_goal = "Restore runs" },
        },
        comments = { { kind = "heads-up", body = "breaks hk check" } },
      }
      local out = view.preview(keyed, detail, 60)
      local joined = text(out)
      assert.matches("Criteria 1/2 met", joined, 1, true)
      assert.matches("  1 ", joined, 1, true)
      assert.matches("records the parent session", joined, 1, true)
      assert.matches("EXC-2773  SERVER-9", joined, 1, true)
      assert.matches("lands with  EXC-2772  Restore runs", joined, 1, true)
      assert.matches("heads-up  breaks hk check", joined, 1, true)
    end)

    it("shows why show failed", function()
      local out = text(view.preview(keyed, { error = "no task matches" }, 60))
      assert.matches("no task matches", out, 1, true)
    end)

    it("leaves out the sections show gave nothing for", function()
      local out = text(view.preview(keyed, { criteria = {}, refs = {}, relations = {}, comments = {} }, 60))
      assert.is_nil(out:find("Refs", 1, true))
      assert.is_nil(out:find("Relations", 1, true))
    end)

    it("draws each section's rule to the width", function()
      local detail = { criteria = { { id = "C1", body = "b", met = true } }, refs = {}, relations = {}, comments = {} }
      local out = view.preview(keyed, detail, 40)
      local rule = vim.iter(out.lines):find(function(line)
        return line:find("Criteria", 1, true) ~= nil
      end) --[[@as string]]
      assert.equal(40, vim.api.nvim_strwidth(rule))
    end)
  end)

  describe("criteria_rows", function()
    it("numbers the criteria and marks the met ones", function()
      local rows = view.criteria_rows({
        { id = "C1", body = "records the parent session", met = true },
        { id = "C2", body = "documents the ledger", met = false },
      })
      local met, unmet = assert(rows[1]), assert(rows[2])
      assert.equal("1  records the parent session", met.text)
      assert.equal("2  documents the ledger", unmet.text)
      assert.are_not.equal(met.mark.icon, unmet.mark.icon)
    end)
  end)

  describe("keybar", function()
    it("sheds the keys that don't fit the width", function()
      local keys =
        { { key = "↵", label = "ticket" }, { key = "t", label = "title" }, { key = "w", label = "wrk ID" } }
      local full = view.keybar(keys, 80)
      local cut = view.keybar(keys, 20)
      assert.equal(6, #full)
      assert.is_true(#cut < #full)
      local width = 0
      for _, chunk in ipairs(cut) do
        width = width + vim.api.nvim_strwidth(chunk[1])
      end
      assert.is_true(width <= 20)
    end)
  end)
end)
