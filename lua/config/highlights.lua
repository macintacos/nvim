-- Custom highlight groups, from the shared palette's roles.

-- The fade steps after each flash, from the flash's and Normal's current colors.
local function set_flash_fade_hl()
  local flash = require("helpers.operator_flash")
  flash.set_fade_hl("FlashYank")
  flash.set_fade_hl("FlashPaste")
end

-- Flash colors for yank/paste feedback (the flash autocmd in lua/config/autocmds.lua). Copy flashes green
-- and paste flashes purple, so it's clear both where the region is and which
-- operation just happened.
---@param p palette.Roles
local function set_flash_hl(p)
  vim.api.nvim_set_hl(0, "FlashYank", { bg = p.green.base, fg = p.bg1 })
  vim.api.nvim_set_hl(0, "FlashPaste", { bg = p.purple.base, fg = p.bg1 })
  set_flash_fade_hl()
end

-- Query matches in mini.pick: solid blocks in the list and the preview.
--
-- The list marks matches at extmark priority 200 and the current row at 201,
-- so the row's colors win over the match's on that row. `reverse` is a flag,
-- and flags survive the override: a match draws as a cyan block on other rows
-- and as a block of the current row's foreground on the current one. Cyan, like
-- the match characters of every other picker.
---@param p palette.Roles
local function set_picker_match_hl(p)
  vim.api.nvim_set_hl(0, "MiniPickMatchRanges", { fg = p.cyan.base, bg = p.bg1, reverse = true, bold = true })
  vim.api.nvim_set_hl(0, "MiniPickPreviewRegion", { fg = p.bg1, bg = p.cyan.base, bold = true })
end

-- Without a palette file the feedback groups, the grep keybar's labels, the wrk
-- picker's normal-mode prompt and task titles, the folded-line cue, the substitute preview's marks and the debugger's signs borrow
-- the scheme's, so yanks, pastes, hovered links, the keybar, the cue, the marks and
-- the signs still show; the palette's colors replace them.
local function set_feedback_fallback_hl()
  for group, scheme_group in pairs({
    FlashYank = "IncSearch",
    FlashPaste = "Visual",
    LinkHover = "Visual",
    LinkHoverIcon = "Visual",
    MiniPickKeybarLabel = "Comment",
    MiniPickPromptPrefixNormal = "Statement",
    MiniPickWrkGoal = "Title",
    GoFoldsCue = "Comment",
    -- Not Search: the substitute float remaps the search groups to nothing.
    SubstitutePreviewMatch = "Visual",
    SubstitutePreviewDelete = "DiffDelete",
    SubstitutePreviewAdd = "DiffAdd",
    DapBreakpoint = "DiagnosticError",
    DapBreakpointRejected = "Comment",
    DapStopped = "DiagnosticWarn",
    DapStoppedLine = "Visual",
  }) do
    vim.api.nvim_set_hl(0, group, { link = scheme_group, default = true })
  end
end

-- Ctrl-hover over a link or path (helpers.links). sel0, the selection color:
-- syntax colors stay legible on it, where bg4 drops accents below 4.5.
---@param p palette.Roles
local function set_link_hover_hl(p)
  vim.api.nvim_set_hl(0, "LinkHover", { bg = p.sel0, underline = true })
  vim.api.nvim_set_hl(0, "LinkHoverIcon", { fg = p.cyan.base, bg = p.sel0 })
end

-- changeset.nvim's unified diff: an added or deleted line's background, and the
-- stronger one behind the characters it changed. Overrides changeset's defaults,
-- which it derives from the theme.
---@param p palette.Roles
local function set_changeset_diff_hl(p)
  vim.api.nvim_set_hl(0, "ChangesetDiffAdd", { bg = p.diff.add })
  vim.api.nvim_set_hl(0, "ChangesetDiffAddText", { bg = p.diff.add_text })
  vim.api.nvim_set_hl(0, "ChangesetDiffDelete", { bg = p.diff.delete })
  vim.api.nvim_set_hl(0, "ChangesetDiffDeleteText", { bg = p.diff.delete_text })
end

---The current tab's background: the tabline's, tinted with `hue` to pick it out.
---@param p palette.Roles
---@param hue string
---@return string
local function tab_sel_bg(p, hue)
  return require("helpers.palette").blend(p.bg2, hue, 0.14)
end

-- Neovim's own groups, where Dracula Pro leaves Neovim's default colors in place
-- or the palette's role table names a different role than Pro does.
---@param p palette.Roles
---@param background "dark"|"light"
---@return table<string, vim.api.keyset.highlight>
local function ui_groups(p, background)
  -- Alucard's bg0 is white, which would raise floats and menus above the editor.
  local float_bg = background == "light" and p.bg1 or p.bg0
  -- Comment's color tinted toward purple, so a closed fold doesn't read as a comment.
  local fold_fg = require("helpers.palette").blend(p.comment, p.purple.base, 0.35)
  return {
    DiagnosticOk = { fg = p.green.base },
    DiagnosticUnderlineOk = { sp = p.green.base, underline = true },
    DiagnosticDeprecated = { sp = p.red.base, strikethrough = true },
    OkMsg = { fg = p.green.base },
    ModeMsg = { fg = p.green.base },
    CurSearch = { link = "IncSearch" },
    QuickFixLine = { bg = p.sel0 },
    WinBar = { fg = p.fg2, bg = p.bg0, bold = true },
    WinBarNC = { fg = p.fg3, bg = p.bg0 },
    FloatShadow = { bg = p.bg4, blend = 80 },
    FloatShadowThrough = { bg = p.bg4, blend = 100 },
    NvimInternalError = { fg = p.red.base, bg = p.red.base },
    LineNr = { fg = p.fg3 },
    -- Pro links it, and modes.nvim's `:hi CursorLineNr guibg=` drops a link.
    CursorLineNr = { fg = p.yellow.base },
    -- Alucard's bg3, lifted toward bg1: at full strength it reads heavy.
    CursorLine = { bg = background == "light" and "#ebe8e2" or p.bg3 },
    SignColumn = { fg = p.fg3 },
    FoldColumn = { fg = p.fg3 },
    NonText = { fg = p.bg4 },
    WinSeparator = { fg = p.bg4 },
    NormalFloat = { bg = float_bg },
    FloatBorder = { fg = p.bg4, bg = float_bg },
    Pmenu = { bg = float_bg },
    PmenuSbar = { bg = float_bg },
    ColorColumn = { bg = p.bg2 },
    Folded = { fg = fold_fg, bg = p.bg2 },
    -- The chevron ending a Go construct folded onto one line, which sits on no band.
    GoFoldsCue = { fg = fold_fg },
    TabLine = { fg = p.comment, bg = p.bg2 },
    TabLineSel = { fg = p.fg2, bg = tab_sel_bg(p, p.cyan.base), bold = true },
    -- The editor's background, so each tab stands out as a pill.
    TabLineFill = { bg = p.bg1 },
    PmenuThumb = { bg = p.bg4 },
    StatusLine = { bg = p.bg0, bold = true },
    StatusLineTerm = { bg = p.bg0, bold = true },
    Search = { bg = p.sel1 },
    PmenuMatch = { fg = p.cyan.base, bg = float_bg },
    DiffAdd = { bg = p.diff.add },
    DiffChange = { bg = p.diff.change },
    DiffDelete = { bg = p.diff.delete },
    DiffText = { bg = p.diff.text },
    Added = { fg = p.green.base },
    Changed = { fg = p.orange.base },
    Removed = { fg = p.red.base },
  }
end

-- Markdown in Dracula's own colors, which Pro's markdown syntax groups follow and
-- its treesitter groups don't.
---@param p palette.Roles
---@return table<string, vim.api.keyset.highlight>
local function markdown_groups(p)
  return {
    ["@markup.heading"] = { fg = p.purple.base, bold = true },
    ["@markup.strong"] = { fg = p.orange.base, bold = true },
    ["@markup.italic"] = { fg = p.yellow.base, italic = true },
    ["@markup.raw"] = { fg = p.green.base },
    ["@markup.link.label"] = { fg = p.pink.base },
    ["@markup.link.url"] = { fg = p.cyan.base, underline = true },
    ["@markup.list"] = { fg = p.cyan.base },
    ["@markup.quote"] = { fg = p.yellow.base, italic = true },
    RenderMarkdownBullet = { link = "@markup.list" },
    RenderMarkdownDash = { fg = p.comment },
  }
end

-- Syntax where Pro's scheme strays from the palette's role table, which every other
-- tool follows. Pro routes regexes through the escape groups, which stay pink.
---@param p palette.Roles
---@param background "dark"|"light"
---@return table<string, vim.api.keyset.highlight>
local function syntax_groups(p, background)
  return {
    -- Alucard's yellow role is an orchid that crowds its pink keywords and purple
    -- constants, so its strings take a teal halfway between green and cyan, at 4.6:1
    -- on bg1.
    String = { fg = background == "light" and "#007d77" or p.yellow.base },
    Character = { link = "String" },
    ["@string.regexp"] = { fg = p.red.base },
    ["@string.regex"] = { link = "@string.regexp" },
    ["@exception"] = { fg = p.pink.base },
    ["@attribute.builtin"] = { link = "@attribute" },
    ["@lsp.type.namespace"] = { fg = p.pink.base },
    ["@lsp.type.typeParameter"] = { fg = p.cyan.base, italic = true },
    ["@attribute.diff"] = { fg = p.cyan.base, italic = true },
    -- The ---/+++ lines, from after/queries/diff/highlights.scm.
    ["@diff.file"] = { fg = p.fg0, bold = true },
    ["@string.special.url"] = { link = "@markup.link.url" },
    -- Pro's own link misspells it.
    ["@function.macro"] = { fg = p.green.base },
    ["@lsp.type.macro"] = { link = "@function.macro" },
    -- Keys in data files, apart from code's fields. JSON5 captures them as keywords,
    -- and TOML's quoted ones come from after/queries/toml/highlights.scm.
    ["@property.json"] = { fg = p.cyan.base },
    ["@keyword.json5"] = { fg = p.cyan.base },
    ["@property.yaml"] = { fg = p.cyan.base },
    ["@property.toml"] = { fg = p.cyan.base },
    ["@property.git_config"] = { fg = p.cyan.base },
    ["@property.kdl"] = { fg = p.cyan.base },
  }
end

-- Plugins Pro doesn't cover, or covers through groups this file recolors.
---@param p palette.Roles
---@param background "dark"|"light"
---@return table<string, vim.api.keyset.highlight>
local function plugin_groups(p, background)
  -- Alucard's yellow role is an orchid; light mode takes a gold dark enough to read.
  local yellow = background == "light" and "#715c0a" or p.yellow.base
  return {
    -- Pro links the signs to the diff groups, which carry line backgrounds here.
    GitSignsAdd = { fg = p.green.base },
    GitSignsAddNr = { fg = p.green.base },
    GitSignsAddLn = { bg = p.diff.add },
    GitSignsChange = { fg = p.orange.base },
    GitSignsChangeNr = { fg = p.orange.base },
    GitSignsChangeLn = { bg = p.diff.change },
    GitSignsDeleteLn = { bg = p.diff.delete },
    -- blink.cmp leaves matches unmarked unless it mimics nvim-cmp, and its borders
    -- in the menu's text color.
    BlinkCmpLabelMatch = { fg = p.cyan.base },
    BlinkCmpMenuBorder = { link = "FloatBorder" },
    BlinkCmpDocBorder = { link = "FloatBorder" },
    BlinkCmpSignatureHelpBorder = { link = "FloatBorder" },
    MiniPickMatchCurrent = { bg = p.sel0 },
    MiniPickPromptPrefix = { fg = p.green.base },
    -- The wrk task picker's prompt in normal mode, purple as the statusline marks normal mode.
    MiniPickPromptPrefixNormal = { fg = p.purple.base, bold = true },
    MiniPickWrkGoal = { fg = p.fg1, bold = true },
    MiniPickHeader = { fg = p.comment },
    -- The live grep's keybar: keys in the border text's color, labels dimmer.
    MiniPickKeybarLabel = { fg = p.comment },
    -- The tab picker's rows, marked as the tabline marks its tabs.
    MiniPickTabCurrent = { fg = p.purple.base, bold = true },
    MiniPickTabUnsaved = { italic = true },
    -- The branch picker's current branch, marked as the tab picker marks the current tab.
    MiniPickBranchCurrent = { fg = p.purple.base, bold = true },
    MiniIndentscopeSymbol = { fg = p.purple.base },
    -- Pro pills visual mode in yellow; here it's pink, like modes.nvim's visual cursor.
    MiniStatuslineModeVisual = { fg = p.bg1, bg = p.pink.base },
    -- A lone match takes fg1: comment text on sel1 falls under the 3:1 band floor.
    SubstitutePreviewMatch = { fg = p.fg1, bg = p.sel1, bold = true },
    SubstitutePreviewDelete = { bg = p.diff.delete_text, strikethrough = true },
    SubstitutePreviewAdd = { bg = p.diff.add_text, bold = true },
    -- The outline's row for the symbol the cursor is in, marked as the pickers mark the
    -- current tab and branch, and tree lines the color <leader>ji draws them in.
    AerialLine = { fg = p.purple.base, bold = true },
    -- sel0 stands out too much for a band that stays on screen beside the code.
    OutlineSelected = { bg = require("helpers.palette").blend(p.bg1, p.purple.base, 0.14) },
    AerialGuide = { link = "Comment" },
    GotolineSelected = { bg = p.sel0 },
    GotolineMatch = { fg = p.cyan.base },
    SnacksPickerMatch = { fg = p.cyan.base },
    SnacksPickerPrompt = { fg = p.green.base },
    SnacksPickerSelected = { fg = p.pink.base },
    SnacksPickerTotals = { fg = p.purple.base },
    SnacksPickerDir = { fg = p.comment },
    SnacksPickerPathHidden = { fg = p.comment },
    SnacksPickerPathIgnored = { fg = p.comment },
    SnacksPickerGitStatusStaged = { fg = p.green.base },
    SnacksPickerGitStatusRenamed = { fg = p.purple.base },
    SnacksPickerGitStatusUnmerged = { fg = p.pink.base },
    SnacksPickerGitStatusIgnored = { fg = p.comment },
    SnacksPickerGitStatusUntracked = { fg = p.comment },
    SnacksImageMath = { link = "@markup.math" },
    WhichKeyIcon = { fg = p.cyan.base },
    WhichKeyIconAzure = { fg = p.cyan.base },
    WhichKeyIconYellow = { fg = p.yellow.base },
    FlashLabel = { fg = p.bg1, bg = p.pink.base, bold = true },
    -- The current tab's number in normal mode's purple; italic names mark a tab
    -- with unsaved changes, as incline's labels mark a modified buffer.
    TabbyNumberSel = { fg = p.purple.base, bg = tab_sel_bg(p, p.cyan.base), bold = true },
    TabbyUnsaved = { fg = p.comment, bg = p.bg2, italic = true },
    TabbyUnsavedSel = { fg = p.fg2, bg = tab_sel_bg(p, p.cyan.base), bold = true, italic = true },
    -- vim.pack's update review tab, in the statusline's update green; when current,
    -- tinted green as other tabs are teal.
    TabbyPack = { fg = p.green.base, bg = p.bg2, bold = true },
    TabbyPackSel = { fg = p.green.base, bg = tab_sel_bg(p, p.green.base), bold = true },
    MiniPickTabPack = { fg = p.green.base, bold = true },
    -- A scratch file's tab, the same way in a sticky note's yellow.
    TabbyScratch = { fg = yellow, bg = p.bg2, bold = true },
    TabbyScratchSel = { fg = yellow, bg = tab_sel_bg(p, yellow), bold = true },
    MiniPickTabScratch = { fg = yellow, bold = true },
    BlinkPairsOrange = { fg = p.orange.base },
    BlinkPairsPurple = { fg = p.purple.base },
    BlinkPairsBlue = { fg = p.cyan.base },
    BlinkPairsUnmatched = { fg = p.red.base },
    MasonHeader = { fg = p.bg1, bg = p.green.base, bold = true },
    MasonHeaderSecondary = { fg = p.bg1, bg = p.cyan.base, bold = true },
    MasonHighlight = { fg = p.cyan.base },
    MasonHighlightBlock = { fg = p.bg1, bg = p.cyan.base },
    MasonHighlightBlockBold = { fg = p.bg1, bg = p.cyan.base, bold = true },
    MasonHighlightSecondary = { fg = p.orange.base },
    MasonHighlightBlockSecondary = { fg = p.bg1, bg = p.orange.base },
    MasonHighlightBlockBoldSecondary = { fg = p.bg1, bg = p.orange.base, bold = true },
    MasonMuted = { fg = p.comment },
    MasonMutedBlock = { fg = p.bg1, bg = p.comment },
    MasonMutedBlockBold = { fg = p.bg1, bg = p.comment, bold = true },
    -- nvim-dap's signs (helpers.dap): breakpoints red, one the adapter rejected
    -- dimmed, and the line the debugger stopped on yellow, on a band tinted with it.
    DapBreakpoint = { fg = p.red.base },
    DapBreakpointRejected = { fg = p.comment },
    DapStopped = { fg = yellow },
    DapStoppedLine = { bg = require("helpers.palette").blend(p.bg1, yellow, 0.14) },
  }
end

---@param groups table<string, vim.api.keyset.highlight>
local function set_groups(groups)
  for name, attrs in pairs(groups) do
    vim.api.nvim_set_hl(0, name, attrs)
  end
end

-- Re-apply on ColorScheme because setting a colorscheme clears custom groups.
-- Fires when the scheme loads at startup (plugin/dracula-pro.lua) and on every
-- 'background' flip, which reloads it. Without a palette file the scheme's own
-- groups stand.
vim.api.nvim_create_autocmd("ColorScheme", {
  group = vim.api.nvim_create_augroup("config_highlights", { clear = true }),
  pattern = "dracula-pro",
  callback = function()
    set_feedback_fallback_hl()
    local p = require("helpers.palette").active()
    if not p then
      set_flash_fade_hl()
      return
    end
    set_groups(ui_groups(p, vim.o.background))
    set_groups(markdown_groups(p))
    set_groups(syntax_groups(p, vim.o.background))
    set_groups(plugin_groups(p, vim.o.background))
    set_flash_hl(p)
    set_picker_match_hl(p)
    set_link_hover_hl(p)
    set_changeset_diff_hl(p)
  end,
})

-- The scheme waits for VimEnter (plugin/dracula-pro.lua), but plugins redraw before
-- then, and those frames would flash Neovim's default colors.
local p = require("helpers.palette").active()
if p then
  vim.api.nvim_set_hl(0, "Normal", { fg = p.fg1, bg = p.bg1 })
  set_groups(ui_groups(p, vim.o.background))
end
