---Moves Neovim, and the files it has open, into the primary worktree once the
---linked worktree it is in is removed, so nothing that reads the working
---directory or a buffer's file finds it gone.
local M = {}

local watcher = assert(vim.uv.new_fs_event())

---The directory the latest `watch()` was asked to watch.
---@type string?
local watched

local rescued = false

---What became of the file buffers under a removed worktree.
---@class worktrunk.rescue.Moved
---@field reopened integer Reopened at the primary worktree's copy.
---@field closed integer Closed because the primary worktree has no copy.
---@field unsaved string[] Modified, so left where they are; relative to the removed worktree.

---The path of `buf`'s file relative to `root`, when `buf` is a listed file buffer under it.
---@param buf integer
---@param root string
---@return string?
local function file_under(buf, root)
  if vim.api.nvim_buf_is_valid(buf) and vim.bo[buf].buflisted and vim.bo[buf].buftype == "" then
    return vim.fs.relpath(root, vim.api.nvim_buf_get_name(buf))
  end
end

---Show `path` in place of `buf` in every window showing `buf`, keeping each view, then wipe `buf`.
---@param buf integer
---@param path string
local function reopen(buf, path)
  local copy = vim.fn.bufadd(path)
  vim.bo[copy].buflisted = true
  for _, win in ipairs(vim.fn.win_findbuf(buf)) do
    vim.api.nvim_win_call(win, function()
      local view = vim.fn.winsaveview()
      vim.api.nvim_win_set_buf(win, copy)
      vim.fn.winrestview(view)
    end)
  end
  if vim.api.nvim_buf_is_valid(buf) then
    vim.api.nvim_buf_delete(buf, {})
  end
end

---Reopen each unmodified file buffer under `root` at its copy under `primary`,
---or close it, keeping its windows, when there is no copy.
---@param root string
---@param primary string
---@return worktrunk.rescue.Moved
local function move_buffers(root, primary)
  local moved = { reopened = 0, closed = 0, unsaved = {} }
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    local rel = file_under(buf, root)
    local copy = rel and vim.fs.joinpath(primary, rel)
    if rel and vim.bo[buf].modified then
      table.insert(moved.unsaved, rel)
    elseif copy and vim.fn.filereadable(copy) == 1 then
      reopen(buf, copy)
      moved.reopened = moved.reopened + 1
    elseif copy then
      require("snacks.bufdelete").delete({ buf = buf, wipe = true })
      moved.closed = moved.closed + 1
    end
  end
  return moved
end

---Where `dir` belongs under `primary`: the same place when that exists, else `primary`.
---@param dir string
---@param root string
---@param primary string
---@return string? # Nil when `dir` isn't under `root`.
local function dir_under(dir, root, primary)
  local rel = vim.fs.relpath(root, dir)
  local copy = rel and vim.fs.joinpath(primary, rel)
  return copy and (vim.fn.isdirectory(copy) == 1 and copy or primary)
end

---Run `:{cmd} {dir}` in `win`.
---@param win integer
---@param cmd "lcd"|"tcd"
---@param dir string
local function chdir(win, cmd, dir)
  vim.api.nvim_win_call(win, function()
    vim.cmd[cmd](vim.fn.fnameescape(dir))
  end)
end

---Move each tab- and window-local directory under `root` to its place under `primary`.
---@param root string
---@param primary string
local function move_local_dirs(root, primary)
  for _, tab in ipairs(vim.api.nvim_list_tabpages()) do
    local tabnr = vim.api.nvim_tabpage_get_number(tab)
    local host = vim.api.nvim_tabpage_get_win(tab)

    ---@type table<integer, string>
    local lcds = {}
    for _, win in ipairs(vim.api.nvim_tabpage_list_wins(tab)) do
      if vim.fn.haslocaldir(win, tabnr) == 1 then
        lcds[win] = vim.fn.getcwd(win, tabnr)
      end
    end

    local tcd = vim.fn.haslocaldir(-1, tabnr) == 1 and dir_under(vim.fn.getcwd(-1, tabnr), root, primary)
    if tcd then
      chdir(host, "tcd", tcd)
    end

    for win, lcd in pairs(lcds) do
      local moved = dir_under(lcd, root, primary)
      -- `:tcd` also cleared the local directory of the window it ran in.
      if moved or (tcd and win == host) then
        chdir(win, "lcd", moved or lcd)
      end
    end
  end
end

---@param n integer
---@return string
local function files(n)
  return n == 1 and "1 file" or n .. " files"
end

---The rescue's notification: where Neovim went, and what became of the removed worktree's buffers.
---@param root string
---@param primary string
---@param moved worktrunk.rescue.Moved
---@return string message
---@return integer level
local function summary(root, primary, moved)
  local lines = {
    ("worktrunk: %s was removed; now in %s"):format(vim.fn.fnamemodify(root, ":~"), vim.fn.fnamemodify(primary, ":~")),
  }
  if moved.reopened > 0 then
    table.insert(lines, ("Reopened %s there"):format(files(moved.reopened)))
  end
  if moved.closed > 0 then
    table.insert(lines, ("Closed %s missing there"):format(files(moved.closed)))
  end
  if #moved.unsaved == 0 then
    return table.concat(lines, "\n"), vim.log.levels.INFO
  end
  local unsaved = table.concat(moved.unsaved, ", ")
  table.insert(lines, ("Unsaved, so still in the removed worktree: %s. :saveas or discard each."):format(unsaved))
  return table.concat(lines, "\n"), vim.log.levels.WARN
end

---Once `dir` is gone, if it is still the one being watched, `:cd` into `primary`
---and move the buffers and local directories under `root` along.
---@param dir string
---@param root string The linked worktree `dir` is in.
---@param primary string
local function rescue(dir, root, primary)
  if watched ~= dir or vim.uv.fs_stat(dir) then
    return
  end
  rescued = true
  vim.cmd.cd(vim.fn.fnameescape(primary))
  local moved = move_buffers(root, primary)
  move_local_dirs(root, primary)
  vim.notify(summary(root, primary, moved))
end

---Watch `dir` for its removal when it sits in a linked worktree.
---@param dir string
local function watch(dir)
  watcher:stop()
  watched = dir
  local argv = { "git", "rev-parse", "--path-format=absolute", "--git-dir", "--git-common-dir", "--show-toplevel" }
  vim.system(argv, { cwd = dir, text = true }, function(res)
    local git_dir, common_dir, root = (res.stdout or ""):match("^(.-)\n(.-)\n(.-)\n$")
    -- A primary worktree's git dir is the common one.
    if watched ~= dir or not common_dir or not root or git_dir == common_dir then
      return
    end
    local primary = vim.fs.dirname(common_dir)
    watcher:start(
      dir,
      {},
      vim.schedule_wrap(function()
        rescue(dir, root, primary)
      end)
    )
  end)
end

---Whether Neovim has been moved out of a removed worktree.
---@return boolean
function M.rescued()
  return rescued
end

---Whether a linked worktree is being watched.
---@return boolean
function M._armed()
  return watcher:is_active() == true
end

---Watch the working directory now and after every `:cd`.
function M.setup()
  -- Moves the removal watch to the new working directory. Fires: after `:cd`;
  -- `:lcd` and `:tcd` leave it on the global one.
  vim.api.nvim_create_autocmd("DirChanged", {
    group = vim.api.nvim_create_augroup("worktrunk.rescue", { clear = true }),
    pattern = "global",
    callback = function()
      watch(vim.fn.getcwd(-1, -1))
    end,
  })
  watch(vim.fn.getcwd(-1, -1))
end

return M
