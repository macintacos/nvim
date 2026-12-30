# Patterns

These are the ways the config already shows things. Before you add a UI element, reuse the pattern that matches it rather than inventing a new one.

## Chrome

The statusline is global and sits on `bg0` (`plugin/mini/statusline.lua`). Only its mode sections, the file's icon, and the green plugin-update count carry color. The file's icon and path sit centered in it on a `bg2` pill shaped like an inactive tab, and the rest of the line stays `bg0`. The icon comes first, in its own mini.icons color. The path is written from the repo root when the file is in a repo.

The tabline shows tab pages, not buffers, as rounded pills sized to their names (`plugin/tabby.lua`), and only once there are two or more tabs. The current tab is tinted cyan and shows its number in purple. vim.pack's update review tab is green, and the tab of a scratch file (`lua/plugins/scratch/`) is yellow.

Each window's filename floats bottom-right in an incline label (`plugin/incline.lua`): the file's icon on its own color, then the name in bold. The statuscolumn draws the fold, sign, and number columns and ends in a `▏` separator (`plugin/mini/statuscolumn.lua`).

The symbol outline is a sidebar at the editor's right edge, which `<leader>jo` opens and focuses (`lua/helpers/outline.lua`). It filters symbols by the same kinds as the `<leader>ji` symbol picker and draws the same tree. Tree lines take the comment color, and each symbol's icon takes its mini.icons color. The outline opens at a fifth of the editor's width, between 24 and 44 columns, and keeps that width when the file changes, so the code beside it doesn't reflow.

The outline's selected row is the current symbol: the innermost one around the code's cursor, or the top-level one above when the cursor is between symbols, or the first one when none is above. The whole row is bold purple, on a band of purple at 14% over `bg1`. The band is fainter against `bg1` than the pickers' `sel0`, because the outline stays on screen while you edit.

The outline and the code follow each other. Moving the code's cursor moves the selected row. Moving through the outline moves the code's cursor to the selected symbol and centers that line in its window. Focusing the outline without moving leaves the code where it was. While the outline has focus, the tabline and statusline still name the file.

## Floats

Every float takes a rounded border (`'winborder'` in `lua/config/options.lua`). Borders are `bg4`. The float itself is `bg0` in dark mode and `bg1` in light mode, so it never sits brighter than the editor. Lazygit's float is the exception: it takes a blank column on its left and right instead of a border, since lazygit draws its own panel borders (`plugin/snacks.lua`).

The winbar's breadcrumb menus preview the file or folder under the cursor in a fixed float over the editor's bottom-right quarter (`plugin/dropbar.lua`), stacked under the menus. Incline's filename labels sit under every float.

A centered picker whose preview is a few lines of detail, rather than a file, stacks the preview under its list as one centered block, the two floats the same width (`lua/plugins/mise-tasks/`).

A picker's keys show as a keybar on the right of the side preview's bottom border, such as `⌥x exclude  ⌥o only` for the live grep. Keys take the border text's color and labels the dimmer `MiniPickKeybarLabel`. State that differs from the defaults goes in the list's footer rather than in a row of its own, so the keybar and the state cost no rows.

A picker whose letter keys act on the current item has two modes, as Neovim does (`lua/plugins/wrk-refs/`). It opens in insert mode, where every key types into the query. Enter switches it to normal mode, so Enter no longer chooses and a letter key does. In normal mode `j` and `k` move, the keybar's letters act, and `i` goes back to insert mode. The prompt shows the mode: its prefix is green with a caret in insert mode, and purple with no caret in normal mode. The keybar lists only the current mode's keys.

When a picker's rows fall into groups, a rule such as `── Other repos ───` sits above the first row of each group after the first, so the boundary holds while the query filters the rows.

The substitute preview spans the editor's foot just above the statusline, where `'inccommand'`'s split would open (`lua/plugins/substitute-preview/`). Its rows copy the lines a `:s` changes, in their syntax colors, behind a gutter of their line numbers that ends in the statuscolumn's `▏`. The title counts the matches and the footer counts the lines that didn't fit.

## Mode colors

Each mode has one color. The statusline's mode section shows it, and `plugin/modes.lua` paints it on the cursor, the cursor line's tint, and the line number.

| Mode | Color | Shows on |
| --- | --- | --- |
| Normal | purple | statusline, a two-mode picker's prompt |
| Insert | green | statusline, cursor line, a two-mode picker's prompt |
| Visual, select | pink | statusline, cursor |
| Replace | orange | statusline, cursor line |
| Command | cyan | statusline |
| Copy (`y`) | yellow | cursor line |
| Delete (`d`), change (`c`) | red | cursor line |
| Format (`=`, `!`, `>`, `<`, and `g` operators such as `gq`) | orange | cursor line |

Copy, delete, change, and format aren't Neovim modes. They are operators waiting for a motion, which modes.nvim colors as if they were modes.

The cursor line takes the mode's color at 14% over `bg1`. Visual and select leave the line to the selection band. In normal mode the cursor line is the plain `bg3` band with a yellow line number.

## What each hue means

Outside the mode colors above, use a hue only for the meanings below, and add a row here before you give one a new meaning. Syntax colors in code follow Dracula Pro's own assignments.

| Hue | Meaning in the UI |
| --- | --- |
| cyan | Matched characters in every picker and in completion, keys in data files, links and URLs |
| green | Prompt prefixes, success, added lines, the plugin-update count |
| pink | Jump labels |
| purple | The current tab's number, the current branch's icon in the branch picker, the current symbol in the symbol outline, the indent scope line, the paste flash |
| red | Errors, removed lines, unmatched brackets, and breakpoints |
| orange | Changed lines |
| yellow | The cursor line number in normal mode, scratch files, and the line the debugger stopped on |

A wrk task's state takes a diagnostic group's color, matching the colors wrk's terminal dashboard gives the states: `DiagnosticInfo` for a task in progress or prepared, `DiagnosticError` for a blocked or unreachable one, `DiagnosticWarn` for a parked one, `DiagnosticOk` for a done one, and `Comment` for a dropped one. Each state has its own octicon, so the icon names the state without the color.

## Signals besides color

Style carries meaning that color alone doesn't:

- Italic marks a modified buffer or a tab with unsaved changes.
- Bold marks the current item, such as the current tab or the filename in its label.
- A Nerd Font glyph sits beside a label rather than replacing it.
- Git signs differ by shape: `┃` marks an added line, `╏` a changed one, and `_` a deleted one (`plugin/gitsigns.lua`).
- Breakpoints differ by shape, all in red: VS Code's codicons mark a plain breakpoint, a conditional one, and a log point, and a rejected one dims to the comment color. The line the debugger stopped on takes a yellow arrow and a band of yellow at 14% over `bg1`, like a mode-colored cursor line (`lua/helpers/dap.lua`).
- The substitute preview strikes through each match on the diff's deleted-text band and sets its replacement in bold on the added-text band. A match previewed before its replacement is typed is bold `fg1` text on the search band. Where the terminal can't draw strikethrough, the bands and the bold mark the change.

## Feedback and motion

A yank flashes the yanked region green, and a paste flashes the pasted region purple, so you see both where the text is and which operation ran. The flash holds solid for 100 ms, then fades out over 120 ms: its band drops to a 20% tint of its hue, with the code's own colors showing on it, then to 11% and 5% before it clears (`lua/helpers/operator_flash.lua`). Every put flashes, smart-paste's included.

The flash's fade is the only animation. `vim.g.snacks_animate = false` in `plugin/snacks.lua` turns off every snacks animation, scrolling included.

Background work shows a braille spinner while it runs, then states its result. The plugin-update check shows the spinner in the statusline, then the count of plugins with updates (`lua/plugins/pack-updates/`).

A task run in a Rex pane ends by stating its result, a green `✓ Done.` or a red `✗ Exited N.`, then waits for Enter before the pane closes (`lua/plugins/mise-tasks/`).

## Folds

A closed fold draws as a braille bar that carries the fold's summary and its size, joined by ` · `, such as `1 line · 7.7%` (`lua/config/folds.lua`). The bar matches mkdnflow's folds, so a folded function and a folded Markdown heading look alike. Its text is the comment color blended 35% toward purple, so a fold doesn't read as a comment.

A Go construct short enough to read as one line of Go is the exception (`lua/plugins/go-folds/`). Closed, it draws as that line, such as `if err != nil { return err }`, in the code's own colors on the editor's background, with no band and no bar. Two marks say it is a fold: the closed-fold chevron in the gutter, and the same chevron after the code, in the bar's text color. The cursor line's band covers it like any line of code. Errors and warnings on its hidden lines show as counts after the chevron, each with its sign's glyph and diagnostic color, where the bar puts them in its summary.

## Messages

A local plugin's message starts with the plugin's name and a colon, then says what went wrong or what to do next, as in `worktrunk: save or discard your unsaved changes first`. Give an error the fix when one exists.

Notifications stack in the bottom-right corner, three rows higher than mini.notify's default so they clear the incline label (`plugin/mini/notify.lua`).

## Refused

No view carries an eyebrow, a small label set above a heading. Let the heading stand alone.
