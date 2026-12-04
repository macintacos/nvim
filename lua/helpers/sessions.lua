local M = {}

---Session name for `dir`: the absolute path with `/` replaced by `%`. Gives
---every project its own file under `MiniSessions.config.directory` while keeping
---the project itself clean — mini.sessions' other mode drops a Session.vim in
---each root. Shared so the writer and every reader agree on the scheme.
---@param dir? string Absolute path; defaults to the current working directory.
---@return string
function M.name(dir)
  return ((dir or vim.fn.getcwd()):gsub("/", "%%"))
end

---OSC 7577 report asking the terminal to resume a bare `nvim` in `cwd` after a
---restart, where the VimEnter restore reopens that directory's session.
---@param cwd string Absolute path
---@param pid number The owning process, the one the terminal runs
---@param time integer Seconds since the Unix epoch
---@param token string The terminal's `$OSC7577_TOKEN`
---@return string
function M.resume_report(cwd, pid, time, token)
  local body = ("pid=%d:time=%d:argv=%s:cwd=%s"):format(pid, time, vim.base64.encode("nvim"), vim.base64.encode(cwd))
  return ("\27]7577;%s:mac=%s\27\\"):format(body, vim.fn.sha256(body .. ":" .. token))
end

return M
