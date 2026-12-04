local sessions = require("helpers.sessions")

describe("helpers.sessions.resume_report", function()
  it("asks the terminal to resume a bare nvim in the directory, signed with the token", function()
    local report = sessions.resume_report("/Users/me/code/app", 4242, 1795543200, "dummy-token-replace-me")

    assert.are.equal(
      "\27]7577;pid=4242:time=1795543200:argv=bnZpbQ==:cwd=L1VzZXJzL21lL2NvZGUvYXBw"
        .. ":mac=0f098842ccdf68e6b6c0bb3054cef55742db337a9a82de5b327ba947a83beeeb\27\\",
      report
    )
  end)
end)
