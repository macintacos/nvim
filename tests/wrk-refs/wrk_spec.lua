local wrk = require("plugins.wrk-refs.wrk")

-- A stub `wrk`: `find` without `--any-repo` answers with this repo's task, with
-- it every task, and `show` with the session its caller left it. Run from a
-- directory holding `fail`, it fails as wrk does.
local STUB = [[#!/bin/sh
if [ -e fail ]; then
  printf '{"ok":false,"code":"store_down","message":"wrk serve is down","next":"wrk doctor"}'
  exit 1
fi
case "$*" in
  find*--any-repo*) printf '{"ok":true,"data":{"tasks":[{"id":"A","goal":"here"},{"id":"B","goal":"there"}]}}' ;;
  find*) printf '{"ok":true,"data":{"tasks":[{"id":"A","goal":"here"}]}}' ;;
  show*) printf '{"ok":true,"data":{"id":"%s","comments":[{"kind":"session","body":"%s"}]}}' "$2" "${CLAUDE_CODE_SESSION_ID-unset}" ;;
esac
]]

describe("wrk-refs.wrk", function()
  ---@type string
  local bin
  local path, session

  before_each(function()
    bin = vim.fn.tempname()
    vim.fn.mkdir(bin, "p")
    vim.fn.writefile(vim.split(STUB, "\n"), bin .. "/wrk")
    vim.fn.setfperm(bin .. "/wrk", "rwxr-xr-x")
    path, session = vim.env.PATH, vim.env.CLAUDE_CODE_SESSION_ID
    vim.env.PATH = bin .. ":" .. path
  end)

  after_each(function()
    vim.env.PATH, vim.env.CLAUDE_CODE_SESSION_ID = path, session
    vim.fn.delete(bin, "rf")
  end)

  describe("find", function()
    it("splits this repo's tasks from the rest", function()
      local tasks = assert(wrk.find(bin))
      assert.same(
        { "A" },
        vim.tbl_map(function(t)
          return t.id
        end, tasks.here)
      )
      assert.same(
        { "B" },
        vim.tbl_map(function(t)
          return t.id
        end, tasks.other)
      )
    end)

    it("says what wrk said when it fails", function()
      vim.fn.writefile({}, bin .. "/fail")
      local tasks, err = wrk.find(bin)
      assert.is_nil(tasks)
      assert.equal("wrk serve is down", err)
    end)
  end)

  describe("show", function()
    it("answers with the task's detail, outside the session Neovim was started in", function()
      vim.env.CLAUDE_CODE_SESSION_ID = "a-claude-session"
      local detail ---@type table?
      wrk.show("01X", bin, function(d)
        detail = d
      end)
      assert.is_true(vim.wait(2000, function()
        return detail ~= nil
      end))
      ---@cast detail -nil
      assert.equal("01X", detail.id)
      assert.equal("unset", detail.comments[1].body)
    end)

    it("answers with the error when show fails", function()
      local detail ---@type wrk-refs.Detail?
      vim.fn.writefile({}, bin .. "/fail")
      wrk.show("01X", bin, function(d)
        detail = d
      end)
      assert.is_true(vim.wait(2000, function()
        return detail ~= nil
      end))
      ---@cast detail -nil
      assert.equal("wrk serve is down", detail.error)
    end)
  end)
end)
