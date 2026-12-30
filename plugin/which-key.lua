-- github.com/folke/which-key.nvim
-- Displays available keybindings in a popup as you type
vim.pack.add({ "https://github.com/folke/which-key.nvim" }, { load = false })

vim.schedule(function()
  vim.cmd.packadd("which-key.nvim")

  local Cmd = require("helpers.mappings").Cmd
  local Kinds = require("plugins.mini-pickers.kinds")
  local Snacks = require("snacks")
  local Windows = require("helpers.windows")
  local Yank = require("helpers.yank")

  -- Call a mini.pick registry picker directly. Going through `:Pick` routes the
  -- options through Vim's command parser, which shell-expands quoted arguments;
  -- under a non-POSIX shell (fish) that expansion fails and prints
  -- "E79: Cannot expand wildcards" before the picker opens.
  ---@param name string Registry picker name.
  ---@param local_opts table? Options for that picker.
  ---@return fun()
  local function pick(name, local_opts)
    return function()
      assert(MiniPick.registry[name], "no mini.pick registry picker named " .. name)(local_opts)
    end
  end

  -- Inside Rex, toggle its lazygit surface, as `ctrl+b g` does; elsewhere, open
  -- lazygit in a Snacks float.
  local function lazygit()
    if vim.env.REX_BIN_DIR == nil then
      Snacks.lazygit.open()
      return
    end
    vim.system(
      { vim.env.REX_BIN_DIR .. "/rex", "do", "surface", "kind=lazygit" },
      {},
      vim.schedule_wrap(function(result)
        if result.code ~= 0 then
          vim.notify("rex do surface kind=lazygit: " .. result.stderr, vim.log.levels.ERROR)
        end
      end)
    )
  end

  -- which-key's default sort pins buffer-local mappings first and splits groups
  -- from plain mappings, which buries `<Space>` and scatters keys that belong
  -- side by side (`p` and `P`). Order by what the key *is* instead; view.lua
  -- appends a natural, case-aware sort, so within a class `p` lands beside `P`.
  ---@param item wk.Item
  ---@return integer
  local function key_class(item)
    local key = item.raw_key
    if key == "<Space>" then
      return 0
    elseif key:match("^%d$") then
      return 1
    elseif key:match("^%a$") then
      return 3
    end
    return 2
  end

  -- Resize, tab, and debug modes' keys hang off keys nobody types: under
  -- <leader>wr, <leader>tm, or <leader>dm they would make it a prefix as well as
  -- a mapping, which which-key settles by timing.
  local RESIZE = "<F35>"
  local TAB_MODE = "<F34>"
  local DEBUG_MODE = "<F33>"

  -- Call an nvim-dap function, loading nvim-dap on first use.
  ---@param method string
  ---@return fun()
  local function dap(method)
    return function()
      require("helpers.dap").load()[method]()
    end
  end

  -- Debug mode's steps. A stop can move the cursor to another tab, so each step
  -- closes the popup for the loop to reopen there, as tab mode's steps do.
  ---@param method string
  ---@return fun()
  local function debug_step(method)
    local call = dap(method)
    return function()
      call()
      require("which-key.view").hide()
    end
  end

  -- Tab mode's steps. pcall: past the ends of the tab list Vim errors, with
  -- nowhere to move and nothing left to close. The popup is a float, which stays
  -- in the tab it opened in, so each step closes it for the loop to reopen here.
  ---@param command string
  ---@return fun()
  local function tab_step(command)
    return function()
      pcall(vim.api.nvim_command, command)
      require("which-key.view").hide()
    end
  end

  -- which-key feeds <Esc> 5s after Neovim loses focus, closing a popup left
  -- open while switching panes. Its setup runs deferred, so drop that autocmd
  -- right after it's created.
  local State = require("which-key.state")
  local state_setup = State.setup
  function State.setup()
    state_setup()
    vim.api.nvim_clear_autocmds({ group = "wk", event = { "FocusLost", "FocusGained" } })
  end

  -- setup() deep-merges this onto its defaults, but wk.Opts declares every key required.
  ---@diagnostic disable-next-line: missing-fields, param-type-mismatch
  require("which-key").setup({
    preset = "helix",
    sort = { "order", key_class },

    -- stylua: ignore
    spec = {
      -- Top-level Things
      { "<leader>?", function() require("which-key").show({ global = false }) end,
        desc = "Buffer Local Keymaps (which-key)", icon = { icon = "󰌌", color = "cyan" } },
      { "<leader>/", pick("grep_live"), desc = "Grep Project", icon = { icon = "󰍉", color = "green" } },
      { "<leader>:", pick("history", { scope = ":" }), desc = "Command History", icon = { icon = "󰞷", color = "azure" } },
      { "<leader>;", function() require("dropbar.api").pick() end, desc = "Pick Breadcrumb", icon = { icon = "󰙅", color = "azure" } },
      { "<leader><leader>", pick("which_key"), desc = "Search All Keybindings", icon = { icon = "󰌌", color = "green" } },

      -- Z — ZZ is mapped in config/keymaps.lua; ZR and ZQ are built-ins, so
      -- which-key only learns them from a description-only entry (no rhs, so no
      -- mapping is created), the same way its own presets label z, g and [ ].
      { "Z", group = "quit/restart", icon = { icon = "󰗼", color = "red" } },
      { "ZR", desc = "Restart Neovim", icon = { icon = "󰜉", color = "red" } },
      { "ZQ", desc = "Quit Without Writing", icon = { icon = "󰅖", color = "red" } },
      { "ZZ", icon = { icon = "󰜉", color = "red" } },

      -- z — which-key's z preset names these, and an entry here replaces the
      -- preset's, so each restates its desc to add an icon.
      { "z<CR>", desc = "Top this line", icon = { icon = "󰘣", color = "blue" } },
      { "zt", desc = "Top this line", icon = { icon = "󰘣", color = "blue" } },
      { "zz", desc = "Center this line", icon = { icon = "󰘢", color = "blue" } },
      { "zb", desc = "Bottom this line", icon = { icon = "󰘡", color = "blue" } },
      { "zs", desc = "Left this line", icon = { icon = "󰘟", color = "blue" } },
      { "ze", desc = "Right this line", icon = { icon = "󰘠", color = "blue" } },
      { "zH", desc = "Half screen to the left", icon = { icon = "󰮹", color = "blue" } },
      { "zL", desc = "Half screen to the right", icon = { icon = "󰮺", color = "blue" } },
      { "za", desc = "Toggle fold under cursor", icon = { icon = "󰦓", color = "cyan" } },
      { "zA", desc = "Toggle all folds under cursor", icon = { icon = "󱓉", color = "cyan" } },
      { "zo", desc = "Open fold under cursor", icon = { icon = "󰐖", color = "cyan" } },
      { "zO", desc = "Open all folds under cursor", icon = { icon = "󰌴", color = "cyan" } },
      { "zc", desc = "Close fold under cursor", icon = { icon = "󰍵", color = "cyan" } },
      { "zC", desc = "Close all folds under cursor", icon = { icon = "󱅁", color = "cyan" } },
      { "zr", desc = "Fold less", icon = { icon = "󰡏", color = "cyan" } },
      { "zm", desc = "Fold more", icon = { icon = "󰡍", color = "cyan" } },
      { "zR", desc = "Open all folds", icon = { icon = "󰕏", color = "cyan" } },
      { "zM", desc = "Close all folds", icon = { icon = "󰕎", color = "cyan" } },
      { "zf", desc = "Create fold", mode = { "n", "x" }, icon = { icon = "󱡠", color = "cyan" } },
      { "zi", desc = "Toggle folding", icon = { icon = "󰨚", color = "cyan" } },
      { "zv", desc = "Show cursor line", icon = { icon = "󰈈", color = "cyan" } },
      { "zx", desc = "Update folds", icon = { icon = "󰑐", color = "cyan" } },
      { "zd", desc = "Delete fold under cursor", icon = { icon = "󰆴", color = "red" } },
      { "zD", desc = "Delete all folds under cursor", icon = { icon = "󰗩", color = "red" } },
      { "zE", desc = "Delete all folds in file", icon = { icon = "󰗨", color = "red" } },
      { "z=", desc = "Spelling suggestions", icon = { icon = "󰓆", color = "green" } },
      { "zg", desc = "Add word to spell list", icon = { icon = "󰗛", color = "green" } },
      { "zw", desc = "Mark word as bad/misspelling", icon = { icon = "󰪗", color = "orange" } },
      { "z%", desc = "Inside nearest block", mode = { "n", "x", "o" }, icon = { icon = "󰅪", color = "purple" } },

      -- g — an entry here replaces which-key's own for built-ins (its preset) and
      -- <Nop> maps, so those restate their desc; keys mapped to an action keep
      -- the keymap's desc and add only an icon.
      { "g%", desc = "Cycle backwards through results", mode = { "n", "x", "o" }, icon = { icon = "󰅪", color = "purple" } },
      { "g,", desc = "Go to [count] newer position in change list", icon = { icon = "󰑏", color = "azure" } },
      { "g;", desc = "Go to [count] older position in change list", icon = { icon = "󰕍", color = "azure" } },
      { "g~", desc = "Toggle case", mode = { "n", "x" }, icon = { icon = "󰬴", color = "orange" } },
      { "gu", desc = "Lowercase", mode = { "n", "x" }, icon = { icon = "󰬵", color = "orange" } },
      { "gU", desc = "Uppercase", mode = { "n", "x" }, icon = { icon = "󰬶", color = "orange" } },
      { "gw", desc = "Format", mode = { "n", "x" }, icon = { icon = "󰉽", color = "cyan" } },
      { "ge", desc = "Prev end of word", mode = { "n", "x", "o" }, icon = { icon = "󰾸", color = "blue" } },
      { "gg", desc = "First line", mode = { "n", "x", "o" }, icon = { icon = "󰞕", color = "blue" } },
      { "gv", desc = "Last visual selection", icon = { icon = "󰒉", color = "blue" } },
      { "gt", desc = "Go to next tab page", icon = { icon = "󰅂", color = "purple" } },
      { "gT", desc = "Go to previous tab page", icon = { icon = "󰅁", color = "purple" } },
      { "g<C-a>", mode = { "n", "x" }, icon = { icon = "󰐙", color = "green" } },
      { "g<C-x>", mode = { "n", "x" }, icon = { icon = "󰍷", color = "green" } },
      { "ga", mode = { "n", "x" }, icon = { icon = "󰉢", color = "cyan" } },
      { "gb", mode = { "n", "x" }, icon = { icon = "󰗧", color = "green" } },
      { "gn", mode = { "n", "x" }, icon = { icon = "󰗧", color = "green" } },
      { "gN", mode = { "n", "x" }, icon = { icon = "󰗧", color = "green" } },
      { "gA", mode = { "n", "x" }, icon = { icon = "󱊂", color = "green" } },
      { "gB", mode = { "n", "x" }, icon = { icon = "󱊂", color = "green" } },
      { "gc", mode = { "n", "x", "o" }, icon = { icon = "󰆉", color = "grey" } },
      { "gd", icon = { icon = "󰆤", color = "azure" } },
      { "gD", icon = { icon = "󰤻", color = "azure" } },
      { "gi", icon = { icon = "󰆧", color = "azure" } },
      { "gy", icon = { icon = "󰰤", color = "azure" } },
      { "gO", icon = { icon = "󰠱", color = "azure" } },
      { "gh", icon = { icon = "󰯗", color = "blue" } },
      { "gf", icon = { icon = "󱠾", color = "purple" } },
      { "gl", icon = { icon = "󰉻", color = "blue" } },
      { "gx", mode = { "n", "x" }, icon = { icon = "󰏌", color = "blue" } },
      { "gS", mode = "x", icon = { icon = "󰅲", color = "orange" } },

      -- [ and ] — mini.bracketed, changeset, smart-paste, and Neovim's defaults
      -- carry their own desc; the preset's built-ins and matchup's % restate it.
      { "[%", desc = "Previous unmatched group", mode = { "n", "x", "o" }, icon = { icon = "󰅪", color = "purple" } },
      { "]%", desc = "Next unmatched group", mode = { "n", "x", "o" }, icon = { icon = "󰅪", color = "purple" } },
      { "[(", desc = "Previous (", icon = { icon = "󰅲", color = "purple" } },
      { "](", desc = "Next (", icon = { icon = "󰅲", color = "purple" } },
      { "[{", desc = "Previous {", icon = { icon = "󰅩", color = "purple" } },
      { "]{", desc = "Next {", icon = { icon = "󰅩", color = "purple" } },
      { "[<", desc = "Previous <", icon = { icon = "󰅮", color = "purple" } },
      { "]<", desc = "Next <", icon = { icon = "󰅮", color = "purple" } },
      { "[s", desc = "Previous misspelled word", icon = { icon = "󰓆", color = "orange" } },
      { "]s", desc = "Next misspelled word", icon = { icon = "󰓆", color = "orange" } },
      { "[m", desc = "Previous method start", icon = { icon = "󰊕", color = "yellow" } },
      { "]m", desc = "Next method start", icon = { icon = "󰊕", color = "yellow" } },
      { "[M", desc = "Previous method end", icon = { icon = "󰊕", color = "yellow" } },
      { "]M", desc = "Next method end", icon = { icon = "󰊕", color = "yellow" } },
      { "[i", mode = { "n", "x", "o" }, icon = { icon = "󰉶", color = "cyan" } },
      { "]i", mode = { "n", "x", "o" }, icon = { icon = "󰉶", color = "cyan" } },
      { "[I", mode = { "n", "x", "o" }, icon = { icon = "󰉶", color = "cyan" } },
      { "]I", mode = { "n", "x", "o" }, icon = { icon = "󰉶", color = "cyan" } },
      { "[t", mode = { "n", "x", "o" }, icon = { icon = "󰒪", color = "yellow" } },
      { "]t", mode = { "n", "x", "o" }, icon = { icon = "󰒪", color = "yellow" } },
      { "[T", mode = { "n", "x", "o" }, icon = { icon = "󰒪", color = "yellow" } },
      { "]T", mode = { "n", "x", "o" }, icon = { icon = "󰒪", color = "yellow" } },
      { "[x", mode = { "n", "x", "o" }, icon = { icon = "󰘭", color = "red" } },
      { "]x", mode = { "n", "x", "o" }, icon = { icon = "󰘭", color = "red" } },
      { "[X", mode = { "n", "x", "o" }, icon = { icon = "󰘭", color = "red" } },
      { "]X", mode = { "n", "x", "o" }, icon = { icon = "󰘭", color = "red" } },
      { "[j", mode = { "n", "o" }, icon = { icon = "󰴠", color = "blue" } },
      { "]j", mode = { "n", "o" }, icon = { icon = "󰴠", color = "blue" } },
      { "[J", mode = { "n", "o" }, icon = { icon = "󰴠", color = "blue" } },
      { "]J", mode = { "n", "o" }, icon = { icon = "󰴠", color = "blue" } },
      { "[l", icon = { icon = "󰍎", color = "orange" } },
      { "]l", icon = { icon = "󰍎", color = "orange" } },
      { "[L", icon = { icon = "󰍎", color = "orange" } },
      { "]L", icon = { icon = "󰍎", color = "orange" } },
      { "[u", icon = { icon = "󰕌", color = "azure" } },
      { "]u", icon = { icon = "󰑎", color = "azure" } },
      { "[U", icon = { icon = "󰕌", color = "azure" } },
      { "]U", icon = { icon = "󰑎", color = "azure" } },
      { "[y", icon = { icon = "󰅍", color = "yellow" } },
      { "]y", icon = { icon = "󰅍", color = "yellow" } },
      { "[Y", icon = { icon = "󰅍", color = "yellow" } },
      { "]Y", icon = { icon = "󰅍", color = "yellow" } },
      { "[p", icon = { icon = "󰆒", color = "yellow" } },
      { "]p", icon = { icon = "󰆒", color = "yellow" } },
      { "[h", icon = { icon = "󰕚", color = "orange" } },
      { "]h", icon = { icon = "󰕚", color = "orange" } },
      { "[c", icon = { icon = "󰆂", color = "orange" } },
      { "]c", icon = { icon = "󰆂", color = "orange" } },
      { "[<Space>", icon = { icon = "󰓴", color = "green" } },
      { "]<Space>", icon = { icon = "󰓳", color = "green" } },
      { "[a", icon = { icon = "󱀲", color = "blue" } },
      { "]a", icon = { icon = "󱀲", color = "blue" } },
      { "[A", icon = { icon = "󱀲", color = "blue" } },
      { "]A", icon = { icon = "󱀲", color = "blue" } },
      { "[<C-t>", icon = { icon = "󰓼", color = "blue" } },
      { "]<C-t>", icon = { icon = "󰓼", color = "blue" } },
      { "[n", mode = "x", icon = { icon = "󰒪", color = "yellow" } },
      { "]n", mode = "x", icon = { icon = "󰒪", color = "yellow" } },
      { "[N", mode = "x", icon = { icon = "󰒪", color = "yellow" } },
      { "]N", mode = "x", icon = { icon = "󰒪", color = "yellow" } },

      -- <C-w> (and <leader>w, its proxy) — the preset's resize and swap keys.
      { "<C-w>+", desc = "Increase height", mode = { "n", "x" }, icon = { icon = "󰁝", color = "blue" } },
      { "<C-w>-", desc = "Decrease height", mode = { "n", "x" }, icon = { icon = "󰁅", color = "blue" } },
      { "<C-w>>", desc = "Increase width", mode = { "n", "x" }, icon = { icon = "󰁔", color = "blue" } },
      { "<C-w><", desc = "Decrease width", mode = { "n", "x" }, icon = { icon = "󰁍", color = "blue" } },
      { "<C-w>=", desc = "Equally high and wide", mode = { "n", "x" }, icon = { icon = "󰇽", color = "blue" } },
      { "<C-w>_", desc = "Max out the height", mode = { "n", "x" }, icon = { icon = "󰡏", color = "blue" } },
      { "<C-w>|", desc = "Max out the width", mode = { "n", "x" }, icon = { icon = "󰡎", color = "blue" } },
      { "<C-w>x", desc = "Swap current with next", mode = { "n", "x" }, icon = { icon = "󰓡", color = "blue" } },

      -- Operators — nvim-surround, nvim-recorder, and cutlass carry their own
      -- desc; fugitive's y<C-G> has none.
      { "ys", icon = { icon = "󰅲", color = "orange" } },
      { "yss", icon = { icon = "󰅲", color = "orange" } },
      { "yS", icon = { icon = "󰅲", color = "orange" } },
      { "ySS", icon = { icon = "󰅲", color = "orange" } },
      { "cs", icon = { icon = "󱃗", color = "orange" } },
      { "cS", icon = { icon = "󱃗", color = "orange" } },
      { "ds", icon = { icon = "󰅲", color = "red" } },
      { "y<C-g>", desc = "Yank Git object of file", icon = { icon = "󰊢", color = "orange" } },
      { "mm", icon = { icon = "󰆐", color = "orange" } },
      { "@", icon = { icon = "󰑋", color = "red" } },
      { "Q", icon = { icon = "󰐊", color = "red" } },
      { "<C-q>", icon = { icon = "󰓡", color = "red" } },
      { "yq", icon = { icon = "󰅍", color = "red" } },
      { "cq", icon = { icon = "󰲶", color = "red" } },
      { "dq", icon = { icon = "󰗩", color = "red" } },
      { "##", icon = { icon = "󰈽", color = "red" } },

      -- a and i text objects — the preset's, restated; matchup's % and Neovim's
      -- treesitter node carry no preset desc (a%/i%) or their own (an/in).
      { "a(", desc = "[(]) block", mode = { "x", "o" }, icon = { icon = "󰅲", color = "purple" } },
      { "a)", desc = "[(]) block", mode = { "x", "o" }, icon = { icon = "󰅲", color = "purple" } },
      { "ab", desc = "[(]) block", mode = { "x", "o" }, icon = { icon = "󰅲", color = "purple" } },
      { "a{", desc = "[{]} block", mode = { "x", "o" }, icon = { icon = "󰅩", color = "purple" } },
      { "a}", desc = "[{]} block", mode = { "x", "o" }, icon = { icon = "󰅩", color = "purple" } },
      { "aB", desc = "[{]} block", mode = { "x", "o" }, icon = { icon = "󰅩", color = "purple" } },
      { "a[", desc = "[] block", mode = { "x", "o" }, icon = { icon = "󰅪", color = "purple" } },
      { "a]", desc = "[] block", mode = { "x", "o" }, icon = { icon = "󰅪", color = "purple" } },
      { "a<", desc = "<> block", mode = { "x", "o" }, icon = { icon = "󰅮", color = "purple" } },
      { "a>", desc = "<> block", mode = { "x", "o" }, icon = { icon = "󰅮", color = "purple" } },
      { "a%", desc = "% block", mode = { "x", "o" }, icon = { icon = "󰅪", color = "purple" } },
      { "at", desc = "tag block", mode = { "x", "o" }, icon = { icon = "󰗀", color = "orange" } },
      { "a'", desc = "' string", mode = { "x", "o" }, icon = { icon = "󰅳", color = "green" } },
      { 'a"', desc = '" string', mode = { "x", "o" }, icon = { icon = "󰅳", color = "green" } },
      { "a`", desc = "` string", mode = { "x", "o" }, icon = { icon = "󰅳", color = "green" } },
      { "aw", desc = "word with ws", mode = { "x", "o" }, icon = { icon = "󰊄", color = "cyan" } },
      { "aW", desc = "WORD with ws", mode = { "x", "o" }, icon = { icon = "󰸲", color = "cyan" } },
      { "as", desc = "sentence", mode = { "x", "o" }, icon = { icon = "󰦨", color = "cyan" } },
      { "ap", desc = "paragraph", mode = { "x", "o" }, icon = { icon = "󰦪", color = "cyan" } },
      { "an", mode = { "x", "o" }, icon = { icon = "󰒪", color = "yellow" } },
      { "i(", desc = "inner [(])", mode = { "x", "o" }, icon = { icon = "󰅲", color = "purple" } },
      { "i)", desc = "inner [(])", mode = { "x", "o" }, icon = { icon = "󰅲", color = "purple" } },
      { "ib", desc = "inner [(])", mode = { "x", "o" }, icon = { icon = "󰅲", color = "purple" } },
      { "i{", desc = "inner [{]}", mode = { "x", "o" }, icon = { icon = "󰅩", color = "purple" } },
      { "i}", desc = "inner [{]}", mode = { "x", "o" }, icon = { icon = "󰅩", color = "purple" } },
      { "iB", desc = "inner [{]}", mode = { "x", "o" }, icon = { icon = "󰅩", color = "purple" } },
      { "i[", desc = "inner []", mode = { "x", "o" }, icon = { icon = "󰅪", color = "purple" } },
      { "i]", desc = "inner []", mode = { "x", "o" }, icon = { icon = "󰅪", color = "purple" } },
      { "i<", desc = "inner <>", mode = { "x", "o" }, icon = { icon = "󰅮", color = "purple" } },
      { "i>", desc = "inner <>", mode = { "x", "o" }, icon = { icon = "󰅮", color = "purple" } },
      { "i%", desc = "inner % block", mode = { "x", "o" }, icon = { icon = "󰅪", color = "purple" } },
      { "it", desc = "inner tag block", mode = { "x", "o" }, icon = { icon = "󰗀", color = "orange" } },
      { "i'", desc = "inner ' string", mode = { "x", "o" }, icon = { icon = "󰅳", color = "green" } },
      { 'i"', desc = 'inner " string', mode = { "x", "o" }, icon = { icon = "󰅳", color = "green" } },
      { "i`", desc = "inner ` string", mode = { "x", "o" }, icon = { icon = "󰅳", color = "green" } },
      { "iw", desc = "inner word", mode = { "x", "o" }, icon = { icon = "󰊄", color = "cyan" } },
      { "iW", desc = "inner WORD", mode = { "x", "o" }, icon = { icon = "󰸲", color = "cyan" } },
      { "is", desc = "inner sentence", mode = { "x", "o" }, icon = { icon = "󰦨", color = "cyan" } },
      { "ip", desc = "inner paragraph", mode = { "x", "o" }, icon = { icon = "󰦪", color = "cyan" } },
      { "in", mode = { "x", "o" }, icon = { icon = "󰒪", color = "yellow" } },

      -- LSP — Neovim's default gr* maps (grr is remapped in plugin/lsp/core.lua),
      -- named the same description-only way as ZR and ZQ above.
      { "gr", group = "lsp", mode = { "n", "x" }, icon = { icon = "󰅩", color = "blue" } },
      { "gra", desc = "Code Action", mode = { "n", "x" }, icon = { icon = "󰛨", color = "yellow" } },
      { "gri", desc = "Goto Implementation", icon = { icon = "󰆧", color = "azure" } },
      { "grn", desc = "Rename Symbol", icon = { icon = "󰑕", color = "orange" } },
      { "grr", desc = "Goto References", icon = { icon = "󱎸", color = "blue" } },
      { "grR", desc = "Goto References in Split", icon = { icon = "󰤻", color = "blue" } },
      { "grt", desc = "Goto Type Definition", icon = { icon = "󰰤", color = "azure" } },
      { "grx", desc = "Run Code Lens", icon = { icon = "󰐍", color = "green" } },

      -- Buffers
      { "<leader>b", group = "buffers", icon = { icon = "󰈔", color = "cyan" } },
      { "<leader>bn", Cmd("bnext"), desc = "Next Buffer", icon = { icon = "󰒭", color = "cyan" } },
      { "<leader>bp", Cmd("bprevious"), desc = "Prev Buffer", icon = { icon = "󰒮", color = "cyan" } },
      { "<leader>bb", function() require("dropbar.api").select_next_context() end, desc = "Breadcrumb Menu", icon = { icon = "󰙅", color = "azure" } },
      { "<leader>bB", pick("buffers"), desc = "Show Open Buffers", icon = { icon = "󰪷", color = "cyan" } },
      { "<leader>bd", function() Snacks.bufdelete() end, desc = "Delete Buffer", icon = { icon = "󰅖", color = "red" } },
      { "<leader>bD", function() Snacks.bufdelete.other() end, desc = "Delete Other Buffers", icon = { icon = "󰱝", color = "red" } },
      { "<leader>by", Cmd("%y"), desc = "Copy Buffer Text", icon = { icon = "󰅍", color = "yellow" } },
      { "<leader>bs", pick("buf_lines", { scope = "current" }), desc = "Search Buffer Lines", icon = { icon = "󱎸", color = "green" } },
      -- snacks' zen overload requires opts, but zen() applies its defaults for nil.
      ---@diagnostic disable-next-line: missing-parameter
      { "<leader>bz", function() Snacks.zen() end, desc = "Zen Mode", icon = { icon = "󱅻", color = "purple" } },

      -- Debug (nvim-dap; in a Rust buffer, <leader>dc offers rust-analyzer's debug targets)
      { "<leader>d", group = "debug", icon = { icon = "󰃤", color = "red" } },
      { "<leader>dc", dap("continue"), desc = "Start / Continue", icon = { icon = "", color = "green" } },
      { "<leader>dl", dap("run_last"), desc = "Run Last Session", icon = { icon = "", color = "green" } },
      { "<leader>db", dap("toggle_breakpoint"), desc = "Toggle Breakpoint", icon = { icon = "", color = "red" } },
      { "<leader>dB",
        function()
          vim.ui.input({ prompt = "Break when: " }, function(condition)
            if condition and condition ~= "" then
              require("helpers.dap").load().set_breakpoint(condition)
            end
          end)
        end,
        desc = "Conditional Breakpoint", icon = { icon = "", color = "red" } },
      { "<leader>dL",
        function()
          vim.ui.input({ prompt = "Log message ({expr} interpolates): " }, function(message)
            if message and message ~= "" then
              require("helpers.dap").load().set_breakpoint(nil, nil, message)
            end
          end)
        end,
        desc = "Log Point", icon = { icon = "", color = "red" } },
      { "<leader>dx", dap("clear_breakpoints"), desc = "Clear Breakpoints", icon = { icon = "󰗩", color = "red" } },
      { "<leader>di", dap("step_into"), desc = "Step Into", icon = { icon = "", color = "blue" } },
      { "<leader>do", dap("step_over"), desc = "Step Over", icon = { icon = "", color = "blue" } },
      { "<leader>dO", dap("step_out"), desc = "Step Out", icon = { icon = "", color = "blue" } },
      { "<leader>dC", dap("run_to_cursor"), desc = "Run to Cursor", icon = { icon = "󰆣", color = "blue" } },
      { "<leader>dp", dap("pause"), desc = "Pause", icon = { icon = "", color = "yellow" } },
      { "<leader>dr", dap("restart"), desc = "Restart", icon = { icon = "", color = "orange" } },
      { "<leader>dt", dap("terminate"), desc = "Terminate", icon = { icon = "", color = "red" } },
      { "<leader>du", function() require("helpers.dap").view().toggle() end, desc = "Toggle Debug View", icon = { icon = "󱂩", color = "cyan" } },
      { "<leader>de", function() require("helpers.dap").view().hover() end, mode = { "n", "x" }, desc = "Evaluate Expression", icon = { icon = "󰈈", color = "cyan" } },
      { "<leader>dw", function() require("helpers.dap").view().add_expr() end, mode = { "n", "x" }, desc = "Watch Expression", icon = { icon = "󰡫", color = "cyan" } },
      { "<leader>dR", function() require("helpers.dap").view().jump_to_view("repl") end, desc = "REPL", icon = { icon = "󰆍", color = "cyan" } },
      { "<leader>dm", function() require("which-key").show({ keys = DEBUG_MODE, loop = true, delay = 0 }) end, desc = "Debug Mode", icon = { icon = "", color = "red" } },
      { DEBUG_MODE, group = "debug mode",
        expand = function()
          -- wk.Spec's [1] and [2] fields type a single mapping, so a list of mappings needs the cast below.
          return {
            { "c", debug_step("continue"), desc = "Continue", icon = { icon = "", color = "green" } },
            { "i", debug_step("step_into"), desc = "Step Into", icon = { icon = "", color = "blue" } },
            { "o", debug_step("step_over"), desc = "Step Over", icon = { icon = "", color = "blue" } },
            { "O", debug_step("step_out"), desc = "Step Out", icon = { icon = "", color = "blue" } },
            { "k", debug_step("up"), desc = "Frame Up", icon = { icon = "󰜷", color = "blue" } },
            { "j", debug_step("down"), desc = "Frame Down", icon = { icon = "󰜮", color = "blue" } },
            { "p", debug_step("pause"), desc = "Pause", icon = { icon = "", color = "yellow" } },
            { "r", debug_step("restart"), desc = "Restart", icon = { icon = "", color = "orange" } },
            { "t", debug_step("terminate"), desc = "Terminate", icon = { icon = "", color = "red" } },
          } --[[@as wk.Spec]]
        end },

      -- Files
      { "<leader>f", group = "files", icon = { icon = "󰉋", color = "cyan" } },
      { "<leader>ff", pick("files"), desc = "Find Files", icon = { icon = "󰈞", color = "green" } },
      { "<leader>fn", Cmd("enew"), desc = "New File", icon = { icon = "󰝒", color = "green" } },
      { "<leader>fo", pick("oldfiles"), desc = "Recent Files", icon = { icon = "󱋡", color = "azure" } },
      { "<leader>ft", function() require("plugins.scratch").open() end, desc = "Scratch Buffer", icon = { icon = "󱞁", color = "yellow" } },
      { "<leader>fe", function() MiniFiles.open() end, desc = "Show mini.files", icon = { icon = "󰙅", color = "cyan" } },
      { "<leader>fE", function() Snacks.explorer() end, desc = "Show Snacks Explorer", icon = { icon = "󰝰", color = "cyan" } },
      { "<leader>fu",
        function()
          MiniFiles.open(vim.api.nvim_buf_get_name(0), true)
        end,
        desc = "Unveil in Explorer", icon = { icon = "󰥨", color = "cyan" } },
      { "<leader>fR", function() Snacks.rename.rename_file() end, desc = "Rename File", icon = { icon = "󰑕", color = "orange" } },
      { "<leader>f=", function() require("conform").format({ async = true, lsp_format = "fallback" }) end, desc = "Format File", icon = { icon = "󰁨", color = "cyan" } },
      { "<leader>fl", function() require("plugins.ftchooser").open() end, desc = "Set Filetype", icon = { icon = "󱁻", color = "orange" } },
      { "<leader>fs", Cmd("w"), desc = "Save File", icon = { icon = "󰆓", color = "green" } },
      { "<leader>fS", Cmd("noautocmd w"), desc = "Save File (no format)", icon = { icon = "󰠘", color = "green" } },

      -- Files > Copy paths (the same actions as <leader>y, kept under their
      -- original prefix)
      { "<leader>fy", group = "copy", icon = { icon = "󰅍", color = "yellow" } },
      { "<leader>fyp", Yank.rel_path, desc = "Relative Path", icon = { icon = "󰈤", color = "yellow" } },
      { "<leader>fyP", Yank.abs_path, desc = "Absolute Path", icon = { icon = "󰿟", color = "yellow" } },
      { "<leader>fyl", Yank.rel_line, desc = "Relative Path:Line", icon = { icon = "󰉻", color = "yellow" } },
      { "<leader>fyL", Yank.abs_line, desc = "Absolute Path:Line", icon = { icon = "󰉻", color = "yellow" } },
      { "<leader>fyn", Yank.filename, desc = "Filename", icon = { icon = "󰓹", color = "yellow" } },
      { "<leader>fyd", Yank.rel_dir, desc = "Relative Dir", icon = { icon = "󰉋", color = "yellow" } },
      { "<leader>fyD", Yank.abs_dir, desc = "Absolute Dir", icon = { icon = "󰉋", color = "yellow" } },
      { "<leader>fyw", Yank.window_paths, desc = "Visible Windows: Relative Paths", icon = { icon = "󰖲", color = "yellow" } },
      { "<leader>fyW", Yank.window_paths_abs, desc = "Visible Windows: Absolute Paths", icon = { icon = "󰖲", color = "yellow" } },

      -- Errors (anything reporting a problem: diagnostics and the fix lists)
      { "<leader>e", group = "errors", icon = { icon = "󰀩", color = "red" } },
      { "<leader>ee", pick("diagnostic", { scope = "all" }), desc = "Diagnostics (Workspace)", icon = { icon = "󰓙", color = "red" } },
      { "<leader>eb", pick("diagnostic", { scope = "current" }), desc = "Diagnostics (Buffer)", icon = { icon = "󰀨", color = "red" } },
      { "<leader>eq", pick("list", { scope = "quickfix" }), desc = "Quickfix List", icon = { icon = "󰉹", color = "orange" } },
      { "<leader>el", pick("list", { scope = "location" }), desc = "Location List", icon = { icon = "󰍎", color = "orange" } },

      -- Git
      { "<leader>g", group = "git", icon = { cat = "filetype", name = "git" } },
      { "<leader>gs", lazygit, desc = "Open Lazygit", icon = { icon = "󰊢", color = "orange" } },
      { "<leader>gl", pick("git_commits"), desc = "Git Log", icon = { icon = "󰜘", color = "orange" } },
      { "<leader>gb", function() require("plugins.branches").pick() end, desc = "Branches", icon = { icon = "󰘬", color = "orange" } },
      { "<leader>gB", pick("git_blame_line"), desc = "Git Blame Line", icon = { icon = "󰭖", color = "orange" } },
      { "<leader>gf",
        function()
          -- `:Pick` would expand `%` itself; doing it here keeps the whole
          -- mapping off the command parser (see the `pick` helper above).
          local path = vim.fn.expand("%:p")
          MiniPick.registry.git_commits({ path = path ~= "" and path or nil })
        end,
        desc = "Git Log File", icon = { icon = "󱋡", color = "orange" } },
      { "<leader>gH", pick("git_hunks", { scope = "unstaged" }), desc = "Git Hunks (unstaged)", icon = { icon = "󰕚", color = "orange" } },
      { "<leader>gj", pick("changeset"), desc = "Jump to Change (Changeset)", icon = { icon = "󰙅", color = "orange" } },
      { "<leader>gP", Cmd("Changeset review"), desc = "PR Review Mode (gutter vs PR base)", icon = { icon = "󰓂", color = "orange" } },
      { "<leader>gG", function() Snacks.gitbrowse() end, desc = "Git Browse (open)", icon = { icon = "󰖟", color = "blue" } },
      { "<leader>gw", group = "worktrees", icon = { icon = "󰘬", color = "orange" } },
      { "<leader>gwt", function() require("plugins.worktrunk").pick() end, desc = "Worktree Picker", icon = { icon = "󰓡", color = "orange" } },
      { "<leader>gw-", function() require("plugins.worktrunk").previous() end, desc = "Previous Worktree", icon = { icon = "󰋚", color = "orange" } },
      { "<leader>gwm", function() require("plugins.worktrunk").default_branch() end, desc = "Default Branch Worktree", icon = { icon = "󰋜", color = "orange" } },
      { "<leader>gwo", function() require("plugins.worktrunk.counterpart").split() end, desc = "Open File in Another Worktree", icon = { icon = "󰈢", color = "orange" } },
      { "<leader>gwd", function() require("plugins.worktrunk.counterpart").diff() end, desc = "Diff File Against Another Worktree", icon = { icon = "󰢪", color = "orange" } },
      { "<leader>gwx", function() require("plugins.worktrunk").remove() end, desc = "Remove This Worktree", icon = { icon = "󰆴", color = "red" } },
      { "<leader>gwM", function() require("plugins.worktrunk").merge() end, desc = "Merge This Worktree", icon = { icon = "󰘭", color = "red" } },

      -- Help
      { "<leader>h", group = "help", icon = { icon = "󰋖", color = "purple" } },
      { "<leader>hh", pick("help"), desc = "Search All Help Docs", icon = { icon = "󰋗", color = "purple" } },
      { "<leader>hc", pick("commands"), desc = "Search All Commands", icon = { icon = "󰞷", color = "purple" } },
      { "<leader>hm", pick("manpages"), desc = "Search All Manpages", icon = { icon = "󰗚", color = "purple" } },
      { "<leader>hM", pick("keymaps"), desc = "Search All Keymaps", icon = { icon = "󰌌", color = "purple" } },
      { "<leader>hk", Cmd("norm! K"), desc = "Lookup Keyword Under Cursor", icon = { icon = "󰺄", color = "purple" } },
      { "<leader>hH", pick("hl_groups"), desc = "Search All Highlights", icon = { icon = "󰏘", color = "purple" } },

      -- Open various UIs
      { "<leader>o", group = "open...", icon = { icon = "󰏌", color = "green" } },
      { "<leader>ol",
        function()
          local success, err = pcall(vim.fn.getloclist(0, { winid = 0 }).winid ~= 0 and vim.cmd.lclose or vim.cmd.lopen)
          if not success and err then
            vim.notify(err, vim.log.levels.ERROR)
          end
        end,
        desc = "Location List", icon = { icon = "󰍎", color = "green" } },
      { "<leader>oq",
        function()
          local success, err = pcall(vim.fn.getqflist({ winid = 0 }).winid ~= 0 and vim.cmd.cclose or vim.cmd.copen)
          if not success and err then
            vim.notify(err, vim.log.levels.ERROR)
          end
        end, desc = "Quickfix List", icon = { icon = "󰉹", color = "green" } },
      { "<leader>on", Cmd("messages"), desc = "Show Messages", icon = { icon = "󰍩", color = "green" } },

      -- Search
      { "<leader>s", group = "search", mode = { "n", "x" }, icon = { icon = "󰍉", color = "green" } },
      { "<leader>sr",
        function()
          local grug = require("grug-far")
          local ext = vim.bo.buftype == "" and vim.fn.expand("%:e")
          grug.open({
            transient = true,
            prefills = {
              filesFilter = ext and ext ~= "" and "*." .. ext or nil,
            },
          })
        end,
        mode = { "n", "x" },
        desc = "Search and Replace", icon = { icon = "󰛔", color = "blue" } },
      { "<leader>ss", pick("buf_lines", { scope = "current" }), desc = "Buffer Lines", icon = { icon = "󱎸", color = "green" } },
      { "<leader>sp", pick("grep_live"), desc = "Grep Project", icon = { icon = "󰍉", color = "green" } },
      { "<leader>sP",
        function()
          -- MiniPickStart fires once the picker is up — the first moment its query
          -- can be seeded with <cword>, which wins over the grep's saved query.
          local word = vim.fn.expand("<cword>")
          if word ~= "" then
            vim.api.nvim_create_autocmd("User", {
              pattern = "MiniPickStart",
              once = true,
              callback = function() MiniPick.set_picker_query({ word }) end,
            })
          end
          MiniPick.registry.grep_live()
        end,
        desc = "Grep Word Under Cursor", icon = { icon = "󰺮", color = "green" } },
      { "<leader>sb", pick("buf_lines", { scope = "all" }), desc = "Search Open Buffer Lines", icon = { icon = "󰪷", color = "green" } },
      { "<leader>sR", pick("resume"), desc = "Resume Last Picker", icon = { icon = "󰦛", color = "green" } },
      { "<leader>sm", pick("marks"), desc = "Marks", icon = { icon = "󰃀", color = "green" } },
      { "<leader>sy", pick("registers"), desc = "Registers", icon = { icon = "󱃔", color = "green" } },
      { "<leader>s/", pick("history", { scope = "/" }), desc = "Search History", icon = { icon = "󰋚", color = "green" } },

      -- Jump to
      { "<leader>j", group = "jump to...", icon = { icon = "󰌑", color = "yellow" } },
      { "<leader>ji", pick("lsp", { scope = "document_symbol" }), desc = "Symbols in File", icon = { icon = "󰠱", color = "yellow" } },
      { "<leader>jI", pick("lsp", { scope = "workspace_symbol_live" }), desc = "Symbols in Workspace", icon = { icon = "󰠲", color = "yellow" } },
      { "<leader>jo", function() require("helpers.outline").toggle() end, desc = "Symbol Outline (sidebar)", icon = { icon = "󰙅", color = "yellow" } },
      { "<leader>jm", pick("lsp", { scope = "document_symbol", kinds = Kinds.FUNCTIONS, name = "LSP (functions)" }), desc = "Functions in File", icon = { icon = "󰊕", color = "yellow" } },
      { "<leader>jM", pick("lsp", { scope = "workspace_symbol", kinds = Kinds.FUNCTIONS, name = "LSP (workspace functions)" }), desc = "Functions in Workspace", icon = { icon = "󰊕", color = "yellow" } },
      { "<leader>jv", pick("lsp", { scope = "document_symbol", kinds = Kinds.VARIABLES, name = "LSP (variables)" }), desc = "Variables in File", icon = { icon = "󰫧", color = "yellow" } },
      { "<leader>jV", pick("lsp", { scope = "workspace_symbol", kinds = Kinds.VARIABLES, name = "LSP (workspace variables)" }), desc = "Variables in Workspace", icon = { icon = "󰫧", color = "yellow" } },
      { "<leader>jt", pick("treesitter"), desc = "Treesitter Nodes", icon = { icon = "󰒪", color = "yellow" } },

      -- Tabs (1-9 go to each open tab, named as the tabline names it)
      { "<leader>t", group = "tabs", icon = { icon = "󰓩", color = "purple" },
        expand = function()
          local tab_name = require("tabby.feature.tab_name")
          -- Single keys only: a 10th tab's "10" would shadow the first's "1".
          local tabs = vim.list_slice(vim.api.nvim_list_tabpages(), 1, 9)
          return vim.tbl_map(function(tab)
            local nr = vim.api.nvim_tabpage_get_number(tab)
            local file = vim.api.nvim_buf_get_name(vim.api.nvim_win_get_buf(vim.api.nvim_tabpage_get_win(tab)))
            return { tostring(nr), function() vim.cmd.tabnext(nr) end,
              desc = tab_name.get(tab), icon = { cat = "file", name = file } }
          end, tabs)
        end },
      {"<leader>t<tab>", Cmd("tabnew"), desc = "New Tab", icon = { icon = "󰝜", color = "purple" } },
      {"<leader>t[", Cmd("tabprevious"), desc = "Previous Tab", icon = { icon = "󰅁", color = "purple" } },
      {"<leader>t]", Cmd("tabnext"), desc = "Next Tab", icon = { icon = "󰅂", color = "purple" } },
      { "<leader>t-", Cmd("tabnext #"), desc = "Last Accessed Tab", icon = { icon = "󰋚", color = "purple" } },
      { "<leader>t<lt>", Cmd("-tabmove"), desc = "Move Tab Left", icon = { icon = "󰁍", color = "purple" } },
      { "<leader>t>", Cmd("+tabmove"), desc = "Move Tab Right", icon = { icon = "󰁔", color = "purple" } },
      {"<leader>td", Cmd("tabclose"), desc = "Close Tab", icon = { icon = "󰭌", color = "red" } },
      {"<leader>tf", Cmd("tabfirst"), desc = "First Tab", icon = { icon = "󰘀", color = "purple" } },
      {"<leader>tl", Cmd("tablast"), desc = "Last Tab", icon = { icon = "󰘁", color = "purple" } },
      {"<leader>tn", Cmd("tabnext"), desc = "Next Tab", icon = { icon = "󰅂", color = "purple" } },
      {"<leader>tN", Cmd("tabnew"), desc = "New Tab", icon = { icon = "󰝜", color = "purple" } },
      {"<leader>tp", Cmd("tabprevious"), desc = "Previous Tab", icon = { icon = "󰅁", color = "purple" } },
      {"<leader>to", Cmd("tabonly"), desc = "Close Other Tabs", icon = { icon = "󰱝", color = "red" } },
      { "<leader>tD", Cmd("tabonly"), desc = "Close Other Tabs", icon = { icon = "󰱝", color = "red" } },
      { "<leader>tr",
        function()
          -- An empty name hands the label back to the focused file.
          local tab_name = require("tabby.feature.tab_name")
          vim.ui.input({ prompt = "Tab name: ", default = tab_name.get_raw(0) }, function(name)
            if name then
              tab_name.set(0, name)
            end
          end)
        end,
        desc = "Rename Tab", icon = { icon = "󰑕", color = "orange" } },
      { "<leader>ts", Cmd("tab split"), desc = "Open Buffer in New Tab", icon = { icon = "󰓪", color = "purple" } },
      { "<leader>tt", pick("tabs"), desc = "Switch Tab", icon = { icon = "󰓩", color = "purple" } },
      { "<leader>tT", "<C-w>T", desc = "Move Window to New Tab", icon = { icon = "󱂬", color = "purple" } },
      { "<leader>tx", Cmd("tabclose"), desc = "Close Tab", icon = { icon = "󰭌", color = "red" } },
      { "<leader>tm", function() require("which-key").show({ keys = TAB_MODE, loop = true, delay = 0 }) end, desc = "Tab Mode", icon = { icon = "󰑖", color = "purple" } },
      { TAB_MODE, group = "tab mode",
        expand = function()
          -- wk.Spec's [1] and [2] fields type a single mapping, so a list of mappings needs the cast below.
          return {
            -- Resize mode's directions rather than <leader>t's [ ] < >: which-key
            -- looks a typed < up as <lt> but files it as <, so it never matches here.
            { "h", tab_step("tabprevious"), desc = "Previous Tab", icon = { icon = "󰅁", color = "purple" } },
            { "l", tab_step("tabnext"), desc = "Next Tab", icon = { icon = "󰅂", color = "purple" } },
            { "H", tab_step("-tabmove"), desc = "Move Tab Left", icon = { icon = "󰁍", color = "purple" } },
            { "L", tab_step("+tabmove"), desc = "Move Tab Right", icon = { icon = "󰁔", color = "purple" } },
            { "x", tab_step("tabclose"), desc = "Close Tab", icon = { icon = "󰭌", color = "red" } },
          } --[[@as wk.Spec]]
        end },
      { "<leader>tw", Cmd("Tabby pick_window"), desc = "Pick Window (All Tabs)", icon = { icon = "󰖲", color = "purple" } },

      -- Toggles
      { "<leader>T", group = "ui/toggles", icon = { icon = "󰔡", color = "yellow" } },
      { "<leader>TL", function() Snacks.toggle.option("relativenumber", { name = "Relative Number" }):toggle() end, desc = "Relative Number", icon = { icon = "󰎠", color = "yellow" } },
      { "<leader>TT", function() Snacks.toggle.treesitter():toggle() end, desc = "Treesitter", icon = { icon = "󰒪", color = "yellow" } },
      { "<leader>Tb", function() Snacks.toggle.option("background", {off = "light", on = "dark", name = "Dark Background"}):toggle() end, desc = "Dark Background", icon = { icon = "󰔎", color = "yellow" } },
      { "<leader>Tc", function() Snacks.toggle.option("conceallevel", { off = 0, on = vim.o.conceallevel > 0 and vim.o.conceallevel or 2, name = "Conceal Level" }):toggle() end, desc = "Conceal Level", icon = { icon = "󰈉", color = "yellow" } },
      { "<leader>Th", function() Snacks.toggle.inlay_hints():toggle() end, desc = "Inlay Hints", icon = { icon = "󰔣", color = "yellow" } },
      { "<leader>Tl", function() Snacks.toggle.line_number():toggle() end, desc = "Line Number", icon = { icon = "󰉻", color = "yellow" } },
      { "<leader>Td", function() Snacks.toggle.dim():toggle() end, desc = "Dim", icon = { icon = "󰃟", color = "yellow" } },
      { "<leader>Ta", function() Snacks.toggle.animate():toggle() end, desc = "Animations", icon = { icon = "󰗘", color = "yellow" } },
      { "<leader>Ts", function() Snacks.toggle.option("spell", { name = "Spelling" }):toggle() end, desc = "Spelling", icon = { icon = "󰓆", color = "yellow" } },
      { "<leader>Tt", function() Snacks.toggle.option("showtabline", { off = 0, on = vim.o.showtabline > 0 and vim.o.showtabline or 2, name = "Tabline" }):toggle() end, desc = "Tabline", icon = { icon = "󰓩", color = "yellow" } },
      { "<leader>Tw", function() Snacks.toggle.option("wrap", { name = "Wrap" }):toggle() end, desc = "Word Wrap", icon = { icon = "󰖶", color = "yellow" } },
      { "<leader>Ti", function() Snacks.toggle.indent():toggle() end, desc = "Indentation", icon = { icon = "󰉶", color = "yellow" } },
      { "<leader>Tp", Cmd("Changeset review"), desc = "PR Review Mode", icon = { icon = "󰓂", color = "yellow" } },
      -- snacks' zen overload requires opts, but zen() applies its defaults for nil.
      ---@diagnostic disable-next-line: missing-parameter
      { "<leader>Tz", function() Snacks.zen() end, desc = "Zen Mode", icon = { icon = "󱅻", color = "yellow" } },

      -- Project (<leader>pp and <leader>pt are mapped in plugin/local/; their entries
      -- below have no rhs, so no mapping is created, and exist to give them icons
      -- alongside the rest of the group.)
      { "<leader>p", group = "project", icon = { icon = "󰉓", color = "green" } },
      { "<leader>pp", desc = "Projects", icon = { icon = "󰃖", color = "green" } },
      { "<leader>pt", icon = { icon = "󰑮", color = "green" } },
      { "<leader>ps", function() require("plugins.scratch").open() end, desc = "Scratch Buffer", icon = { icon = "󱞁", color = "green" } },
      { "<leader>pS", function() require("plugins.scratch").float() end, desc = "Scratch Buffer (Float)", icon = { icon = "󰚸", color = "green" } },

      -- Plugins
      { "<leader>P", group = "plugins", icon = { icon = "󰏗", color = "azure" } },
      { "<leader>Pp", icon = { icon = "󰘬", color = "azure" } },
      { "<leader>Pc", function() require("plugins.pack-updates").check(true) end, desc = "Check for Updates", icon = { icon = "󰍉", color = "azure" } },
      { "<leader>Pu", Cmd("packupdate"), desc = "Update Plugins", icon = { icon = "󰚰", color = "azure" } },
      { "<leader>PU", Cmd("packupdate!"), desc = "Update Plugins (force, no confirm)", icon = { icon = "󰇚", color = "azure" } },
      { "<leader>Ps", Cmd("packupdate ++offline"), desc = "Show Plugin Status", icon = { icon = "󰋼", color = "azure" } },
      { "<leader>Pr", Cmd("packupdate ++lockfile"), desc = "Restore to Lockfile", icon = { icon = "󰁯", color = "azure" } },
      { "<leader>Ph", Cmd("checkhealth vim.pack"), desc = "Health Check", icon = { icon = "󰗶", color = "azure" } },
      { "<leader>Pd",
        function()
          -- vim.pack.del() requires an explicit list of names; gather the plugins
          -- on disk that no vim.pack.add() references this session (active == false).
          local unused = vim.tbl_map(function(p) return p.spec.name end,
            vim.tbl_filter(function(p) return not p.active end, vim.pack.get(nil, { info = false })))
          if #unused == 0 then
            vim.notify("No unused plugins to remove", vim.log.levels.INFO)
            return
          end
          local prompt = ("Remove %d unused plugin(s)?\n%s"):format(#unused, table.concat(unused, ", "))
          if vim.fn.confirm(prompt, "&Yes\n&No", 2) == 1 then
            vim.pack.del(unused)
          end
        end,
        desc = "Clean Unused Plugins", icon = { icon = "󰃢", color = "azure" } },
      { "<leader>PR", Cmd("restart"), desc = "Restart Neovim", icon = { icon = "󰜉", color = "red" } },

      -- Quit
      { "<leader>q", group = "quit", icon = { icon = "󰗼", color = "red" } },
      { "<leader>qq", Cmd("qa"), desc = "Quit All", icon = { icon = "󰗼", color = "red" } },
      { "<leader>qw", Cmd("wq"), desc = "Write & Quit", icon = { icon = "󰆓", color = "red" } },
      { "<leader>qW", Cmd("wqa"), desc = "Write All & Quit All", icon = { icon = "󰆔", color = "red" } },
      { "<leader>q!", Cmd("qa!"), desc = "Force Quit All (discard changes)", icon = { icon = "󰅜", color = "red" } },

      -- UI (<leader>ux is registered by Snacks.toggle in plugin/illuminate.lua,
      -- which supplies its own icon reflecting the enabled/disabled state)
      { "<leader>u", group = "ui", icon = { icon = "󰙵 ", color = "cyan" } },

      -- Windows
      { "<leader>w", group = "window", proxy = "<C-w>", icon = { icon = "󰕰", color = "blue" } },
      { "<leader>w-", Cmd("rightbelow sb"), desc = "Split Window Horizontal", icon = { icon = "󰤼", color = "blue" } },
      { "<leader>w/", Cmd("vertical rightbelow sb"), desc = "Split Window Vertical", icon = { icon = "󰤻", color = "blue" } },
      { "<leader>wr", function() require("which-key").show({ keys = RESIZE, loop = true }) end, desc = "Resize Mode", icon = { icon = "󰩨", color = "blue" } },
      { RESIZE, group = "resize",
        expand = function()
          -- wk.Spec's [1] and [2] fields type a single mapping, so a list of mappings needs the cast below.
          return {
            { "h", function() Windows.resize("h") end, desc = "Left", icon = { icon = "󰁍", color = "blue" } },
            { "j", function() Windows.resize("j") end, desc = "Down", icon = { icon = "󰁅", color = "blue" } },
            { "k", function() Windows.resize("k") end, desc = "Up", icon = { icon = "󰁝", color = "blue" } },
            { "l", function() Windows.resize("l") end, desc = "Right", icon = { icon = "󰁔", color = "blue" } },
          } --[[@as wk.Spec]]
        end },
      { "<leader>wd", "<C-w>c", desc = "Delete Window", icon = { icon = "󰖭", color = "red" } },
      { "<leader>wD",
        function()
          -- Count non-floating windows in the current tab; :only closes every
          -- one but the current, so bail with a notice when this is the last.
          local wins = vim.tbl_filter(function(win)
            return vim.api.nvim_win_get_config(win).relative == ""
          end, vim.api.nvim_tabpage_list_wins(0))
          if #wins <= 1 then
            vim.notify("No other windows to close", vim.log.levels.INFO)
            return
          end
          vim.cmd.only()
        end,
        desc = "Delete Other Windows", icon = { icon = "󰖯", color = "red" } },
      { "<leader>wt", function() require("plugins.scratch").tab() end, desc = "Scratch Buffer (Tab)", icon = { icon = "󱞁", color = "blue" } },
      { "<leader>wT", function() require("plugins.scratch").float() end, desc = "Scratch Buffer (Float)", icon = { icon = "󱂬", color = "blue" } },
      -- snacks' zen overload requires opts, but zen() applies its defaults for nil.
      ---@diagnostic disable-next-line: missing-parameter
      { "<leader>wz", function() Snacks.zen() end, desc = "Zen Mode", icon = { icon = "󱅻", color = "blue" } },

      -- Actions (things that change the code under the cursor)
      { "<leader>x", group = "actions", icon = { icon = "󰌵", color = "yellow" } },
      { "<leader>xr", vim.lsp.buf.rename, desc = "Rename Symbol (LSP)", icon = { icon = "󰑕", color = "yellow" } },

      -- Yank (anything that ends up on the `+` register)
      { "<leader>y", group = "yank", icon = { icon = "󰅍", color = "yellow" } },
      { "<leader>yy", Yank.rel_path, desc = "Relative Path", icon = { icon = "󰈤", color = "yellow" } },
      { "<leader>yY", Yank.abs_path, desc = "Absolute Path", icon = { icon = "󰿟", color = "yellow" } },
      { "<leader>yl", Yank.rel_line, desc = "Relative Path:Line", icon = { icon = "󰉻", color = "yellow" } },
      { "<leader>yL", Yank.abs_line, desc = "Absolute Path:Line", icon = { icon = "󰉻", color = "yellow" } },
      { "<leader>yn", Yank.filename, desc = "Filename", icon = { icon = "󰓹", color = "yellow" } },
      { "<leader>yd", Yank.rel_dir, desc = "Relative Dir", icon = { icon = "󰉋", color = "yellow" } },
      { "<leader>yD", Yank.abs_dir, desc = "Absolute Dir", icon = { icon = "󰉋", color = "yellow" } },
      { "<leader>yw", Yank.window_paths, desc = "Visible Windows: Relative Paths", icon = { icon = "󰖲", color = "yellow" } },
      { "<leader>yW", Yank.window_paths_abs, desc = "Visible Windows: Absolute Paths", icon = { icon = "󰖲", color = "yellow" } },
      { "<leader>ya", Yank.buffer_paths, desc = "All Buffers: Relative Paths", icon = { icon = "󰪷", color = "yellow" } },
      { "<leader>yA", Yank.buffer_paths_abs, desc = "All Buffers: Absolute Paths", icon = { icon = "󰪷", color = "yellow" } },
      { "<leader>yt", Yank.buffer_text, desc = "Buffer Text", icon = { icon = "󰈚", color = "yellow" } },
      { "<leader>yc", Yank.cwd, desc = "Working Directory", icon = { icon = "󱂵", color = "yellow" } },
      { "<leader>yx", Yank.diagnostics, desc = "Diagnostics on Line", icon = { icon = "󰀨", color = "red" } },
      { "<leader>ym", Yank.markdown_link, desc = "Markdown Link to Line", icon = { icon = "󰍔", color = "yellow" } },

      -- Yank > git and github
      { "<leader>yg", group = "git", icon = { cat = "filetype", name = "git" } },
      { "<leader>ygh", Yank.commit_hash, desc = "Line's Commit Hash (short)", icon = { icon = "󰐣", color = "orange" } },
      { "<leader>ygH", Yank.commit_hash_full, desc = "Line's Commit Hash (full)", icon = { icon = "󰐣", color = "orange" } },
      { "<leader>ygd", Yank.commit_date, desc = "Line's Commit Date", icon = { icon = "󰃭", color = "orange" } },
      { "<leader>yga", Yank.commit_author, desc = "Line's Commit Author", icon = { icon = "󰀄", color = "orange" } },
      { "<leader>ygm", Yank.commit_summary, desc = "Line's Commit Subject", icon = { icon = "󰍩", color = "orange" } },
      { "<leader>ygu", Yank.gh_commit, desc = "Link: Line's Commit", icon = { icon = "󰊤", color = "blue" } },
      { "<leader>ygb", Yank.gh_blame, desc = "Link: Blame at Line", icon = { icon = "󰭖", color = "blue" } },
      { "<leader>ygl", Yank.gh_permalink, desc = "Link: Permalink to Line", icon = { icon = "󰌹", color = "blue" } },
      { "<leader>ygf", Yank.gh_file, desc = "Link: File on Branch", icon = { icon = "󱅷", color = "blue" } },
      { "<leader>ygr", Yank.gh_repo, desc = "Link: Repo", icon = { icon = "󰳏", color = "blue" } },
      { "<leader>ygB", Yank.branch, desc = "Branch Name", icon = { icon = "󰘬", color = "orange" } },
      { "<leader>ygc", Yank.head_sha, desc = "HEAD Commit Hash", icon = { icon = "󰜘", color = "orange" } },
    },
  })
end)
