local map = require("helpers.mappings").map

local function augroup(name)
  return vim.api.nvim_create_augroup("__personal_" .. name, { clear = true })
end

-- Disable automatic comment continuation on new lines.
-- By default, Neovim inserts comment leaders when pressing Enter (r),
-- opening a new line with o/O (o), or auto-wrapping text (c). This removes
-- all three so new lines are always plain text.
-- Markdown gets r and o back so `> ` blockquotes continue: n:> is the only
-- repeating leader in its 'comments' (the bullet rules carry f), so list
-- continuation stays mkdnflow's.
-- Fires: on every FileType detection (overrides ftplugin defaults).
vim.api.nvim_create_autocmd("FileType", {
  pattern = "*",
  callback = function(event)
    ---@diagnostic disable-next-line: param-type-mismatch -- 0.13 types `:remove()` as string-only, but a flag list needs a table: "roc" removes nothing
    vim.opt_local.formatoptions:remove({ "r", "o", "c" })
    if event.match == "markdown" then
      vim.opt_local.formatoptions:append("ro")
    end
  end,
})

-- Reload buffers whose files a terminal job deleted and then recreated, such as a
-- git checkout to a branch without the file and back. 'autoread's file watchers
-- miss a recreated file, and Neovim checks timestamps itself only on FocusGained.
-- Fires: when a terminal job finishes or you leave terminal mode.
-- Skips nofile buffers (scratch, floating windows) that have no backing file.
vim.api.nvim_create_autocmd({ "TermClose", "TermLeave" }, {
  group = augroup("checktime"),
  callback = function()
    if vim.o.buftype ~= "nofile" then
      vim.cmd("checktime")
    end
  end,
})

-- Flash the text a yank or a put just touched, so you see where it is and which
-- operation ran: FlashYank for a yank, FlashPaste for a put. Deletes and changes
-- also fire TextYankPost, and don't flash.
-- Fires: after every yank, delete, change, or put, smart-paste's included.
vim.api.nvim_create_autocmd({ "TextYankPost", "TextPutPost" }, {
  group = augroup("flash_operator"),
  callback = function(event)
    if event.event == "TextPutPost" then
      require("helpers.operator_flash").region("FlashPaste")
    elseif vim.v.event.operator == "y" then
      require("helpers.operator_flash").region("FlashYank")
    end
  end,
})

-- Equalize split dimensions after a terminal/window resize.
-- Without this, resizing the terminal leaves splits lopsided. The command
-- iterates every tab with "tabdo wincmd =" to rebalance all of them, then
-- returns to the tab you were on so your focus isn't disrupted.
-- Fires: whenever the outer terminal or GUI window changes size.
vim.api.nvim_create_autocmd({ "VimResized" }, {
  group = augroup("resize_splits"),
  callback = function()
    local current_tab = vim.fn.tabpagenr()
    vim.cmd("tabdo wincmd =")
    vim.cmd("tabnext " .. current_tab)
  end,
})

-- Under `nvim -M`, keep only file buffers unmodifiable.
-- -M clears the global 'modifiable', which every new buffer copies, so the
-- scratch buffers plugins draw in (picker lists, previews) can't be written and
-- mini.pick's outline errors on its empty lines. 'write' stays off either way.
-- Fires: when a file is read, or a buffer starts for one not yet on disk.
local started_modifiable = vim.go.modifiable --[[@as boolean]]
if not started_modifiable then
  vim.go.modifiable = true
  vim.api.nvim_create_autocmd({ "BufReadPost", "BufNewFile" }, {
    group = augroup("readonly_files"),
    callback = function(event)
      vim.bo[event.buf].modifiable = false
    end,
  })
end

-- Restore the cursor to the last edited position when reopening a file.
-- Neovim stores the previous cursor location in the '" mark. This reads that
-- mark and jumps to it, so you pick up where you left off. A per-buffer flag
-- prevents running twice if the same buffer is re-read. gitcommit buffers are
-- excluded because you always want to start at the top of a new commit message.
-- Fires: after a buffer's content is read from disk.
vim.api.nvim_create_autocmd("BufReadPost", {
  group = augroup("last_loc"),
  callback = function(event)
    local exclude = { "gitcommit" }
    local buf = event.buf
    if vim.tbl_contains(exclude, vim.bo[buf].filetype) or vim.b[buf]._last_loc then
      return
    end
    vim.b[buf]._last_loc = true
    local mark = vim.api.nvim_buf_get_mark(buf, '"')
    local lcount = vim.api.nvim_buf_line_count(buf)
    if mark[1] > 0 and mark[1] <= lcount then
      pcall(vim.api.nvim_win_set_cursor, 0, mark)
    end
  end,
})

-- Map "q" to close transient/informational buffers (help, quickfix, etc.).
-- These buffer types are read-only or ephemeral — you rarely need the full
-- :q/:bd workflow to dismiss them. Marking them as unlisted keeps them out of
-- the buffer list, and the "q" keymap closes the window and wipes the buffer.
-- vim.schedule defers the keymap so it doesn't collide with the ftplugin load.
-- Fires: when any of the listed filetypes are detected.
vim.api.nvim_create_autocmd("FileType", {
  group = augroup("close_with_q"),
  pattern = {
    "PlenaryTestPopup",
    "checkhealth",
    "dbout",
    "gitsigns-blame",
    "grug-far",
    "help",
    "lspinfo",
    "neotest-output",
    "neotest-output-panel",
    "neotest-summary",
    "qf",
    "spectre_panel",
    "startuptime",
    "tsplayground",
  },
  callback = function(event)
    vim.bo[event.buf].buflisted = false
    vim.schedule(function()
      map("Quit buffer", "n", "q", function()
        vim.cmd("close")
        pcall(vim.api.nvim_buf_delete, event.buf, { force = true })
      end, {
        buffer = event.buf,
        silent = true,
      })
    end)
  end,
})

-- Hide man page buffers from the buffer list.
-- When you open a man page with :Man or K, it creates a regular listed buffer
-- that clutters :ls and buffer-switching pickers. Marking it unlisted keeps it
-- accessible but out of the way.
-- Fires: when a buffer's filetype is set to "man".
vim.api.nvim_create_autocmd("FileType", {
  group = augroup("man_unlisted"),
  pattern = { "man" },
  callback = function(event)
    vim.bo[event.buf].buflisted = false
  end,
})

-- Enable line wrapping and spell checking for prose-oriented filetypes.
-- Code files benefit from nowrap + no spell, but text, markdown, commit
-- messages, and similar filetypes are easier to read and write with soft
-- wrapping and spell suggestions enabled. `nofile` buffers get no spell: LSP
-- hover and signature floats are markdown too, but hold generated docs.
-- Fires: when a buffer's filetype matches any of the listed prose types.
vim.api.nvim_create_autocmd("FileType", {
  group = augroup("wrap_spell"),
  pattern = { "text", "plaintex", "typst", "gitcommit", "markdown" },
  callback = function(event)
    vim.wo[0][0].wrap = true
    vim.wo[0][0].spell = vim.bo[event.buf].buftype ~= "nofile"
  end,
})

-- Register a labeled <localleader> group with which-key for markdown
-- buffers so the buffer-local <localleader>X mappings configured in
-- plugin/mkdnflow.lua and any future markdown-specific <localleader>
-- mappings surface under a single named group.
-- Fires: when a buffer's filetype is set to markdown.
vim.api.nvim_create_autocmd("FileType", {
  group = augroup("markdown_localleader"),
  pattern = { "markdown" },
  callback = function(event)
    local ok, wk = pcall(require, "which-key")
    if ok then
      ---@cast wk -?
      wk.add({
        { "<localleader>", group = "markdown", buffer = event.buf, icon = { icon = "󰍔", color = "blue" } },
      })
    end
  end,
})

-- Force conceallevel to 0 for JSON files.
-- Some colorschemes or plugins set conceallevel > 0, which hides quotes and
-- colons in JSON — making the file look broken or hard to edit. This ensures
-- JSON is always displayed verbatim.
-- Fires: when a buffer's filetype is set to json, jsonc, or json5.
vim.api.nvim_create_autocmd({ "FileType" }, {
  group = augroup("json_conceal"),
  pattern = { "json", "jsonc", "json5" },
  callback = function()
    vim.wo[0][0].conceallevel = 0
  end,
})

-- Automatically create missing intermediate directories when saving a file.
-- This lets you :e a/b/c/new_file.lua and :w without manually running mkdir
-- first. The URL guard (matching "proto://") prevents this from firing on
-- remote/protocol paths like scp:// or oil://.
-- Fires: just before a buffer is written to disk.
vim.api.nvim_create_autocmd({ "BufWritePre" }, {
  group = augroup("auto_create_dir"),
  callback = function(event)
    if event.match:match("^%w%w+:[\\/][\\/]") then
      return
    end
    local file = vim.uv.fs_realpath(event.match) or event.match
    vim.fs.mkdir(vim.fn.fnamemodify(file, ":p:h"), { parents = true })
  end,
})

-- Auto-apply chezmoi templates when editing source files in the chezmoi directory.
-- chezmoi manages dotfiles via a source-of-truth directory (~/.local/share/chezmoi).
-- This hooks into chezmoi.nvim's file watcher so that saving a source file
-- automatically runs "chezmoi apply" for that target, keeping dotfiles in sync
-- without leaving the editor. Requires https://github.com/xvzc/chezmoi.nvim.
-- Fires: when opening or creating a file under the chezmoi source directory.
vim.api.nvim_create_autocmd({ "BufRead", "BufNewFile" }, {
  pattern = { os.getenv("HOME") .. "/.local/share/chezmoi/*" },
  callback = function(ev)
    local bufnr = ev.buf
    local edit_watch = function()
      -- The buffer may be gone by the time this runs (session restore churns
      -- through buffers, picker previews wipe them), so re-check validity.
      if not vim.api.nvim_buf_is_valid(bufnr) then
        return
      end
      require("chezmoi.commands.__edit").watch(bufnr)
    end
    vim.schedule(edit_watch)
  end,
})

-- Let a window scroll past the end of its file or help page, so the last lines sit
-- 'scrolloff' rows up like every other line. Floats and plugin lists stay off:
-- their content fits the window, and scrolling would push their first rows out.
-- WinNew catches a float opened on the buffer its origin window shows, which
-- copies that window's value and fires no BufWinEnter.
-- Fires: whenever a window opens or a buffer is shown in one.
vim.api.nvim_create_autocmd({ "WinNew", "BufWinEnter" }, {
  group = augroup("scrolloffpad"),
  callback = function()
    local reads = vim.list_contains({ "", "help" }, vim.bo.buftype)
    vim.wo.scrolloffpad = (reads and vim.api.nvim_win_get_config(0).relative == "") and 1 or 0
  end,
})

-- Sets cursorcolumn only in the windows that have focus. mini.files is left out:
-- it conceals each line's path prefix, so the column lands right of the cursor. So is
-- the symbol outline, a list whose rows are all there is to select.
vim.api.nvim_create_autocmd({ "WinEnter", "BufEnter" }, {
  callback = function()
    vim.wo.cursorcolumn = not vim.list_contains({ "minifiles", "aerial" }, vim.bo.filetype)
  end,
})
vim.api.nvim_create_autocmd({ "WinLeave" }, {
  callback = function()
    vim.wo.cursorcolumn = false
  end,
})

-- Sweep orphaned ShaDa temp files left behind by interrupted writes.
-- Neovim writes the ShaDa file atomically: it dumps to main.shada.tmp.<a-z>
-- then renames the result over main.shada. If nvim is killed mid-write (reboot,
-- terminal/tmux closed, SIGKILL) the temp is orphaned. Once all 26 slots (.a-.z)
-- are occupied, writes fail with "E138: All ... files exist". This removes temps
-- untouched for 60s+; a real write renames within milliseconds, so the age guard
-- never deletes a temp a concurrent nvim instance is actively writing.
-- Fires: once, on startup.
vim.api.nvim_create_autocmd("VimEnter", {
  group = augroup("shada_cleanup"),
  callback = function()
    local dir = vim.fn.stdpath("state") .. "/shada"
    for _, path in ipairs(vim.fn.glob(dir .. "/*.tmp.*", true, true)) do
      local stat = vim.uv.fs_stat(path)
      if stat and os.time() - stat.mtime.sec > 60 then
        vim.uv.fs_unlink(path)
      end
    end
  end,
})

-- Highlight .tmpl files properly, using ../../syntax/gotmpl.vim
vim.api.nvim_create_autocmd({ "BufRead", "BufNewFile" }, {
  group = vim.api.nvim_create_augroup("gotmpl_highlight", { clear = true }),
  pattern = "*.tmpl",
  callback = function()
    local filename = tostring(vim.fn.expand("%:t"))
    local ext = filename:match(".*%.(.-)%.tmpl$")

    -- Add more extension to syntax mappings here if you need to.
    local ext_filetypes = {
      sh = "bash",
      fish = "fish",
      go = "go",
      html = "html",
      json = "json",
      md = "markdown",
      toml = "toml",
      xsh = "xsh",
      yaml = "yaml",
      yml = "yaml",
    }

    if ext and ext_filetypes[ext] then
      -- Set the primary filetype
      vim.bo.filetype = ext_filetypes[ext]

      -- Mark this buffer as a template so conform.nvim skips format-on-save
      -- and nvim-lint skips linting; also hide LSP/lint diagnostics for the
      -- buffer since template directives produce nonsense parse errors.
      vim.b.is_tmpl = true
      vim.diagnostic.enable(false, { bufnr = 0 })

      -- Define embedded Go template syntax
      vim.cmd([[
        syntax include @gotmpl syntax/gotmpl.vim
        syntax region gotmpl start="{{" end="}}" contains=@gotmpl containedin=ALL
        syntax region gotmpl start="{%" end="%}" contains=@gotmpl containedin=ALL
      ]])
    end
  end,
})
