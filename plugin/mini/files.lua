-- github.com/nvim-mini/mini.files
-- Navigate and edit the filesystem as a column-view text buffer.
-- Docs: https://github.com/nvim-mini/mini.files/blob/main/doc/mini-files.txt
vim.pack.add({ { src = "https://github.com/nvim-mini/mini.files", version = "stable" } })

local map = require("helpers.mappings").map
local Paths = require("helpers.paths")

-- Half the screen width, used for the preview pane
local function preview_width()
  return math.floor(vim.o.columns * 0.5)
end

-- Measures the widest entry in a directory listing buffer so we can
-- auto-fit the preview column to its content instead of a fixed width.
-- Directory lines follow the format /<path_id>/<icon>/<name> where
-- the path_id and separators are concealed — we only measure icon+name.
-- Returns nil when the buffer isn't a directory listing.
---@param buf_id integer
---@return integer?
local function directory_content_width(buf_id)
  local lines = vim.api.nvim_buf_get_lines(buf_id, 0, -1, false)
  local max_width, found = 0, false
  for _, line in ipairs(lines) do
    local icon, name = line:match("^/%d+/(.-)/(.*)")
    if icon then
      ---@cast name -?
      found = true
      local w = vim.fn.strdisplaywidth(icon) + vim.fn.strdisplaywidth(name)
      if w > max_width then
        max_width = w
      end
    end
  end
  return found and max_width or nil
end

---@type string?
local cut_line = nil

-- The entry yy yanked. `line` is its buffer line, path index included, which
-- mini.files reads as a copy once pasted; the register holds only `path`.
---@type { path: string, line: string, is_dir: boolean }?
local yanked = nil

-- The name a copy of `name` takes: `name` while it's free, else the first free
-- `stem (n).ext`. A copy of `foo (1).lua` counts from `foo`, not `foo (1)`.
---@param name string
---@param is_dir boolean
---@param taken fun(name: string): boolean
---@return string
local function copy_name(name, is_dir, taken)
  local stem, ext = name:match("^(.+)(%.[^.]+)$")
  if is_dir or not stem then
    stem, ext = name, ""
  end
  stem = (stem:gsub(" %(%d+%)$", ""))

  local n, candidate = 0, name
  while taken(candidate) do
    n = n + 1
    candidate = ("%s (%d)%s"):format(stem, n, ext)
  end
  return candidate
end

-- The line that pastes a copy of the yanked entry into `buf`, which shows
-- `dir`. A name is taken if it's on disk, which catches gitignored entries the
-- buffer hides, or in the buffer, which catches pastes not yet synchronized.
---@param buf integer
---@param dir string
---@param entry { path: string, line: string, is_dir: boolean }
---@return string
local function copy_line(buf, dir, entry)
  local listed = {}
  for _, line in ipairs(vim.api.nvim_buf_get_lines(buf, 0, -1, false)) do
    listed[line:match("^/.-/.-/([^/]*)") or line:match("^[^/]*")] = true
  end

  local name = copy_name(vim.fs.basename(entry.path), entry.is_dir, function(candidate)
    return listed[candidate] or vim.uv.fs_stat(vim.fs.joinpath(dir, candidate)) ~= nil
  end)
  return entry.line:match("^/.-/.-/") .. name
end

-- Ignored entry names keyed by the directory holding them.
---@type table<string, table<string, true>?>
local ignored_cache = {}

-- How many direct children each directory hides, for the window footer.
---@type table<string, integer>
local hidden_counts = {}

-- Asking git once per directory instead of per entry keeps the filter cheap.
-- --directory collapses a wholly ignored tree into a single entry, so
-- node_modules costs one line rather than thousands.
---@param dir string
---@return table<string, true>
local function ignored_in(dir)
  if ignored_cache[dir] then
    return ignored_cache[dir]
  end
  local set, count = {}, 0
  local out = vim.fn.systemlist({
    "git",
    "-C",
    dir,
    "ls-files",
    "--others",
    "--ignored",
    "--exclude-standard",
    "--directory",
  })
  if vim.v.shell_error == 0 then
    for _, rel in ipairs(out) do
      local name = (rel:gsub("/$", ""))
      set[name] = true
      -- Nested paths keep a separator; only the direct children are hidden here
      if not name:find("/") then
        count = count + 1
      end
    end
  end
  ignored_cache[dir], hidden_counts[dir] = set, count
  return set
end

---@param entry { path: string, name: string }
---@return boolean
local function filter_tracked(entry)
  return not ignored_in(vim.fs.dirname(entry.path))[entry.name]
end

local function filter_all()
  return true
end

local show_ignored = false

local augroup = vim.api.nvim_create_augroup("mini_files_config", { clear = true })

-- Drop the git-ignore cache when the explorer closes, so the next session is
-- classified against a fresh `git ls-files`. Clearing on open would land after
-- the first window update -- mini.files fires that event last -- and leave the
-- hidden-count footer blank for the rest of the session.
vim.api.nvim_create_autocmd("User", {
  group = augroup,
  pattern = "MiniFilesExplorerClose",
  callback = function()
    ignored_cache, hidden_counts = {}, {}
  end,
})

-- Keep the preview pane width proportional when the terminal is resized
vim.api.nvim_create_autocmd("VimResized", {
  group = augroup,
  callback = function()
    local ok, files = pcall(require, "mini.files")
    if not ok then
      return
    end
    ---@cast files -?
    local width = preview_width()
    files.config.windows.width_preview = width
    pcall(files.refresh, { windows = { width_preview = width } })
  end,
})

-- The path a mini.files window is showing, or nil if it isn't one.
---@param win_id integer
---@return string?
local function window_path(win_id)
  local state = require("mini.files").get_explorer_state()
  for _, win in ipairs(state and state.windows or {}) do
    if win.win_id == win_id then
      return win.path
    end
  end
end

-- Cap window height at 70% of screen, auto-fit directory preview columns to
-- their content width instead of using the full preview width, and badge the
-- border with the number of gitignored entries the filter is hiding
vim.api.nvim_create_autocmd("User", {
  group = augroup,
  pattern = "MiniFilesWindowUpdate",
  ---@param args { data: { win_id: integer, buf_id: integer } }
  callback = function(args)
    local win_id = args.data.win_id
    local buf_id = args.data.buf_id
    local config = vim.api.nvim_win_get_config(win_id)
    local changed = false

    local max_height = math.floor(vim.o.lines * 0.7)
    if config.height > max_height then
      config.height = max_height
      changed = true
    end

    local files = require("mini.files")
    if config.width == files.config.windows.width_preview then
      local content_width = directory_content_width(buf_id)
      if content_width then
        config.width = content_width + 1
        changed = true
      end
    end

    if config.border and config.border ~= "none" then
      local dir = window_path(win_id)
      local n = (not show_ignored) and dir and hidden_counts[dir] or 0
      local footer = n > 0 and (" %d hidden "):format(n) or ""
      local current = type(config.footer) == "table" and config.footer[1][1] or ""
      if current ~= footer then
        config.footer, config.footer_pos = footer, "right"
        changed = true
      end
    end

    if changed then
      vim.api.nvim_win_set_config(win_id, config)
    end
  end,
})

-- Show a file preview from its top each time the explorer redraws it. mini.files
-- saves every window's cursor before a redraw, so a preview scrolled with J/K
-- would otherwise come back scrolled when the cursor returns to that file.
vim.api.nvim_create_autocmd("User", {
  group = augroup,
  pattern = "MiniFilesWindowUpdate",
  ---@param args { data: { win_id: integer } }
  callback = function(args)
    local path = window_path(args.data.win_id)
    if path and vim.fn.filereadable(path) == 1 then
      vim.api.nvim_win_set_cursor(args.data.win_id, { 1, 0 })
    end
  end,
})

-- Disable scrolloff inside mini.files windows so entries at the top
-- and bottom of the list aren't pushed away from the edge
vim.api.nvim_create_autocmd("FileType", {
  group = augroup,
  pattern = "minifiles",
  callback = function()
    vim.opt_local.scrolloff = 0
  end,
})

-- Buffer-local keymaps set each time a new explorer buffer is created
vim.api.nvim_create_autocmd("User", {
  group = augroup,
  pattern = "MiniFilesBufferCreate",
  ---@param args { data: { buf_id: integer } }
  callback = function(args)
    local buf = args.data.buf_id
    local files = require("mini.files")

    -- <CR>: open file (closing the explorer) or expand directory. If the
    -- buffer has pending edits, apply them first so go_in's close_on_file
    -- doesn't trip the "Close without synchronization?" prompt.
    -- synchronize() always calls vim.fn.confirm; stub it to return 1 (Yes)
    -- so fs actions apply silently.
    map("Open file or expand directory", "n", "<CR>", function()
      if vim.bo[buf].modified then
        local orig_confirm = vim.fn.confirm
        ---@diagnostic disable-next-line: duplicate-set-field
        vim.fn.confirm = function()
          return 1
        end
        local ok, err = pcall(files.synchronize)
        ---@diagnostic disable-next-line: duplicate-set-field
        vim.fn.confirm = orig_confirm
        if not ok then
          vim.notify(tostring(err), vim.log.levels.ERROR)
          return
        end
      end
      local entry = files.get_fs_entry()
      if entry then
        files.go_in({ close_on_file = true })
      end
    end, { buffer = buf })

    -- Insert-mode <CR>: drop back to normal mode instead of inserting a
    -- newline. After typing a name with `o`/`i`, Enter feels like commit;
    -- landing in normal mode lets the existing n-mode <CR> sync and open.
    map("Leave insert mode", "i", "<CR>", "<Esc>", { buffer = buf })

    -- Route :w through BufWriteCmd. mini.files creates scratch buffers
    -- (buftype=nofile) which would otherwise reject :w with E382.
    vim.bo[buf].buftype = "acwrite"

    -- Intercept :w to trigger synchronize instead of a regular file write —
    -- prompts the user to confirm pending file system changes
    vim.api.nvim_create_autocmd("BufWriteCmd", {
      buffer = buf,
      callback = function()
        files.synchronize()
      end,
    })

    -- :q (and therefore :wq, :x) closes the whole explorer, matching
    -- the q / <Esc> keymap behavior. Scheduled so the original :q
    -- finishes first, then files.close() cleans up the rest.
    vim.api.nvim_create_autocmd("QuitPre", {
      buffer = buf,
      callback = function()
        vim.schedule(function()
          pcall(files.close)
        end)
      end,
    })

    -- <C-s>: synchronize pending filesystem changes with a confirm prompt.
    -- Overrides the global <C-s> mapping for this buffer because the global
    -- one uses <cmd>w<cr>, which runs :w in a restricted context where
    -- vim.fn.confirm returns its default (Yes) without prompting — silently
    -- auto-applying changes. Feeding <Esc> afterwards exits insert/visual
    -- mode so the keymap behaves consistently across modes.
    map("Synchronize mini.files", { "n", "i", "x", "s" }, "<C-s>", function()
      files.synchronize()
      local esc = vim.api.nvim_replace_termcodes("<Esc>", true, false, true)
      vim.api.nvim_feedkeys(esc, "n", false)
    end, { buffer = buf })

    -- I: reveal gitignored entries, hidden by default. Shadows the built-in
    -- insert-at-line-start, which has no use here — names are edited with i/o.
    map("Toggle gitignored files", "n", "I", function()
      show_ignored = not show_ignored
      files.refresh({ content = { filter = show_ignored and filter_all or filter_tracked } })
    end, { buffer = buf })

    -- H: jump the explorer back to the current working directory.
    -- Useful when nested deep in a tree and you want to start over from
    -- the project root without closing and reopening the explorer.
    map("Go to cwd root", "n", "H", function()
      files.open(vim.uv.cwd(), false)
    end, { buffer = buf })

    -- q / <Esc>: close the explorer, synchronizing first so any pending
    -- edits are not silently dropped — the confirm prompt still runs.
    local function sync_and_close()
      files.synchronize()
      files.close()
    end

    map("Sync and close", "n", "q", sync_and_close, { buffer = buf })
    map("Sync and close", "n", "<Esc>", sync_and_close, { buffer = buf })

    -- mm: cut the entry under the cursor. Stashes the entire buffer line
    -- (including the concealed /<path_id>/ prefix) in a module-local
    -- variable and removes it from the buffer. Preserving the path_id is
    -- what lets a subsequent paste be recognized by mini.files's diff as
    -- a move rather than a delete + create.
    map("Cut entry (paste with p)", "n", "mm", function()
      local lnum = vim.api.nvim_win_get_cursor(0)[1]
      local line = vim.api.nvim_buf_get_lines(buf, lnum - 1, lnum, false)[1]
      if not line or line == "" then
        return
      end
      cut_line = line
      vim.api.nvim_buf_set_lines(buf, lnum - 1, lnum, false, {})
    end, { buffer = buf })

    -- yy: yank the entry under the cursor for p to paste a copy of. The
    -- register gets only its absolute path, so pasting outside the explorer
    -- puts down the path rather than mini.files' raw line.
    map("Yank entry (paste a copy with p)", "n", "yy", function()
      local entry = files.get_fs_entry()
      if not entry then
        vim.notify("mini.files: no entry under cursor", vim.log.levels.WARN)
        return
      end
      yanked = {
        path = entry.path,
        line = vim.api.nvim_get_current_line(),
        is_dir = entry.fs_type == "directory",
      }
      vim.fn.setreg(vim.v.register, entry.path)
    end, { buffer = buf })

    -- p / P: paste below / above the cursor the entry cut with mm, or else a
    -- copy of the entry yanked with yy while the register still holds its
    -- path. Nothing touches the disk until the user synchronizes
    -- (:w / <C-s> / q), so this is safe to undo by closing without sync.
    ---@param lnum integer Line to paste below
    local function paste(lnum)
      local line
      if cut_line then
        line, cut_line = cut_line, nil
      elseif yanked and vim.fn.getreg(vim.v.register) == yanked.path then
        line = copy_line(buf, assert(window_path(vim.api.nvim_get_current_win())), yanked)
      else
        vim.notify("mini.files: nothing to paste", vim.log.levels.WARN)
        return
      end
      vim.api.nvim_buf_set_lines(buf, lnum, lnum, false, { line })
      vim.api.nvim_win_set_cursor(0, { lnum + 1, 0 })
    end

    map("Paste entry below", "n", "p", function()
      paste(vim.api.nvim_win_get_cursor(0)[1])
    end, { buffer = buf })
    map("Paste entry above", "n", "P", function()
      paste(vim.api.nvim_win_get_cursor(0)[1] - 1)
    end, { buffer = buf })

    -- <M-p>: toggle the preview pane on/off. Flipping the config flag
    -- alone doesn't redraw, so we re-set the current branch to force
    -- mini.files to rebuild the layout with the new preview setting.
    map("Toggle preview pane", "n", "<M-p>", function()
      files.config.windows.preview = not files.config.windows.preview
      local state = files.get_explorer_state()
      if state then
        local branch = vim.list_slice(state.branch, 1, state.depth_focus)
        files.set_branch(branch, { depth_focus = state.depth_focus })
      end
    end, { buffer = buf })

    -- J / K: scroll the preview (the column right of the focused one) half a
    -- page. mini.files reads only the first 'lines' lines of a file into its
    -- preview, so the rest of the file loads on the first scroll.
    ---@param direction "down"|"up"
    local function scroll_preview(direction)
      local state = files.get_explorer_state()
      local wins = state and state.windows or {}
      local cur = vim.api.nvim_get_current_win()
      for i, win in ipairs(wins) do
        local preview = wins[i + 1]
        if win.win_id == cur and preview then
          local preview_buf = vim.api.nvim_win_get_buf(preview.win_id)
          local truncated = vim.api.nvim_buf_line_count(preview_buf) == vim.o.lines
          if truncated and vim.fn.filereadable(preview.path) == 1 then
            -- A NUL past mini.files' binary sniff reads back as "\n", which set_lines rejects
            local lines = vim.split(table.concat(vim.fn.readfile(preview.path), "\n"), "\n")
            vim.api.nvim_buf_set_lines(preview_buf, 0, -1, false, lines)
          end
          require("helpers.windows").scroll_half_page(preview.win_id, direction)
          return
        end
      end
    end

    map("Scroll preview down", "n", "J", function()
      scroll_preview("down")
    end, { buffer = buf })
    map("Scroll preview up", "n", "K", function()
      scroll_preview("up")
    end, { buffer = buf })

    -- yp / yP: yank the path of the entry under the cursor to the system
    -- clipboard. yp gives a path relative to the repo root, yP the absolute
    -- path. In visual mode, copies one path per selected line, newline-
    -- separated. Visual mode reads the live selection via line("v") /
    -- line(".") rather than '< / '> (those reflect the *previous*
    -- selection until exit), then feeds <Esc> so yank also exits visual
    -- mode like Vim's default y.
    local function copy_paths(transform)
      return function()
        local mode = vim.fn.mode()
        local lnums = {}
        if mode == "v" or mode == "V" or mode == "\22" then
          local s = math.min(vim.fn.line("v"), vim.fn.line("."))
          local e = math.max(vim.fn.line("v"), vim.fn.line("."))
          for i = s, e do
            table.insert(lnums, i)
          end
          local esc = vim.api.nvim_replace_termcodes("<Esc>", true, false, true)
          vim.api.nvim_feedkeys(esc, "n", false)
        else
          lnums = { vim.api.nvim_win_get_cursor(0)[1] }
        end

        local paths = {}
        for _, lnum in ipairs(lnums) do
          local entry = files.get_fs_entry(buf, lnum)
          if entry then
            table.insert(paths, transform(entry.path))
          end
        end
        if #paths == 0 then
          vim.notify("mini.files: no entry under cursor", vim.log.levels.WARN)
          return
        end
        vim.fn.setreg("+", table.concat(paths, "\n"))
        vim.notify(("Copied %d path%s to clipboard"):format(#paths, #paths == 1 and "" or "s"))
      end
    end

    map(
      "Copy relative path",
      { "n", "x" },
      "yp",
      copy_paths(function(p)
        return vim.fs.relpath(Paths.root(p), p) or p
      end),
      { buffer = buf }
    )

    map(
      "Copy absolute path",
      { "n", "x" },
      "yP",
      copy_paths(function(p)
        return p
      end),
      { buffer = buf }
    )

    -- f / F: live grep scoped to a directory in the explorer. The explorer
    -- synchronizes and closes first, the same exit q takes: its windows are
    -- floats, so leaving them up would make the picker open its choice into the
    -- explorer itself rather than the window behind it.
    local function grep_entry(path, fs_type)
      sync_and_close()
      vim.schedule(function()
        require("plugins.mini-pickers.grep").pick_in(path, fs_type)
      end)
    end

    -- F: grep the directory the focused column is showing.
    map("Grep focused directory", "n", "F", function()
      local state = files.get_explorer_state()
      if not state then
        return
      end
      grep_entry(state.branch[state.depth_focus], "directory")
    end, { buffer = buf })

    -- f: grep the entry under the cursor -- a directory greps inside it, a
    -- file greps only that file.
    map("Grep entry under cursor", "n", "f", function()
      local entry = files.get_fs_entry()
      if not entry then
        vim.notify("mini.files: no entry under cursor", vim.log.levels.WARN)
        return
      end
      grep_entry(entry.path, entry.fs_type)
    end, { buffer = buf })
  end,
})

require("mini.files").setup({
  content = {
    filter = filter_tracked,
  },
  windows = {
    preview = true,
    width_preview = preview_width(),
  },
  options = {
    use_as_default_explorer = true,
  },
})
