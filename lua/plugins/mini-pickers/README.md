# mini-pickers

Customised entries for [mini.pick](https://github.com/nvim-mini/mini.pick)'s registry, wired up by `require("plugins.mini-pickers").setup()` in `plugin/mini/pick.lua`.

The registry entries this replaces are shipped by mini.pick and mini.extra; only the parts that needed different behaviour live here.

## Pickers

| `:Pick …`         | What changes                                                                 |
| ----------------- | ---------------------------------------------------------------------------- |
| `files`           | Always `rg`, hidden files included, plus a list of ignored paths. `<Space>` toggles the preview instead of the global `<C-p>`. Matches the filename before the directories too, so `buzfoo` finds `foo/buz.ts`. |
| `grep_live`       | Hits grouped under a virtual file header, with the line number right-aligned. Files ranked so tests and lockfiles sink, with path filters, a sort cycle, and the last query kept per session. |
| `lsp document_symbol` | Rendered as the file's outline — a real tree, not a flat list.            |
| `lsp workspace_symbol` | Rows stripped of their doubled `[Kind]` and path prefixes.              |
| `git_blame_line`  | New picker: commits that touched the line under the cursor.                   |
| `which_key`       | New picker: every mapping which-key's popup can reach, keyed and grouped. `<leader><leader>` opens it. |
| `tabs`            | New picker: the open tabs, numbered and named as the tabline shows them, plus a last row that opens a new tab. It hangs centered just under the tabline and starts on the current tab. `<leader>tt` opens it. |

The other `lsp` scopes (`references`, `definition`, …) are location lists with no symbol structure to recover. `locations.lua` only thins their rows to the path, with the `line:col` right-aligned — the side preview shows the line itself, so the query matches paths alone. `grr` opens the `references` one, and `grR` opens it with `<CR>` and `<C-v>` swapped, so the chosen reference lands in a vertical split.

## The side preview

mini.pick draws its preview *in place of* the list. `preview.lua` hangs a second float right of the list instead, showing the current item as it moves:

```text
┌─ list (40%) ──────────┐┌─ preview (the rest) ───────────────────────┐
│ 󰢱 lua/init.lua        ││ local M = {}                               │
│   return M         12 ││ …the file, the hit's line highlighted      │
└───────────────────────┘└────────────────────────────────────────────┘
```

A picker opts in with `window = preview.window()` — `files`, `grep_live`, every `lsp` scope, and the [scratch](../scratch/) picker do; `vim.ui.select` and the rest keep the single window. Below `MIN_COLUMNS` (120) there is no room beside the list, so it takes the whole width and the preview stacks on top, each a fixed share of the editor's height:

```text
┌─ preview (40%) ───────────────┐
│ …the file, the hit's line     │
└───────────────────────────────┘
┌─ list (25%) ──────────────────┐
│ 󰢱 lua/init.lua                │
└───────────────────────────────┘
```

The float is filled by the picker's own `source.preview`, which is what makes location items land on their line: `MiniPick.default_preview` positions the cursor in whichever window shows the buffer it is handed, not the picker's. The landing line then sits 30% down, like the LSP jumps.

mini.pick fires no event when the current item moves, so the float re-renders after every key the picker reads (`keys.lua`, since `vim.on_key` misses them), on `MiniPickMatch` for async items and query changes, and re-fits itself on `VimResized`, switching between the two layouts as the editor crosses `MIN_COLUMNS`.

A picker that places its preview itself calls `preview.attach(fill, list_win, float_config)` from its own `MiniPickStart` hook. It gets the same re-rendering and teardown, and `float_config` builds the float from the list window's config, or returns nil to close it while there's no room. `attach` sets the float's border and z-index to the list's and keeps it from taking focus. The [mise-tasks](../mise-tasks/) picker hangs its INFO float under the list this way.

## The files picker

`MiniPick.builtin.files` picks a tool at runtime — `rg`, then `fd`, then `git`, then a Lua walk — and hardcodes the arguments it calls it with. `files.lua` spells the `rg` call out instead, so the flags are ours:

```sh
rg --files --color=never --hidden --glob '!.git' . CLAUDE.md
```

`--hidden` is what puts `.mise/tasks/`, `.emmyrc.json`, and `.github/` in the results at all; rg walks past dotfiles without it, and `!.git` is then the one directory it must be kept out of.

Files an ignore file hides are a separate problem, and **`M.extra` in `files.lua` is the list of them** — `CLAUDE.md` and `.env` to start with. They are appended as literal path arguments, which is the only spelling that beats `.gitignore` while leaving the rest of the listing alone:

| Approach                    | Result                                                     |
| --------------------------- | ---------------------------------------------------------- |
| `-g 'CLAUDE.md'`            | Outranks `.gitignore`, but one positive glob turns the run into a whitelist — nothing else is listed. |
| `--ignore-file` with `!CLAUDE.md` | Loses to `.gitignore`; exclusions in that file still apply, un-ignores do not. |
| `. CLAUDE.md` as path args  | Everything under `.`, plus the ignored path. What this uses. |

Two consequences, both handled in `_postprocess`/`_command`: rg prefixes the paths it walks from `.` with `./` but returns the extras bare, so a file reachable both ways arrives twice under two spellings; and it errors on a path that does not exist, so extras missing from the project are dropped before the call rather than listed for every repo that has no `CLAUDE.md`.

Nothing expands the entries — the spawn has no shell — so each is a plain relative path to a file or a directory, never a glob.

mini.pick's matcher wants the query's characters in path order, so on its own `buzfoo` can never find `foo/buz.ts`. `files.lua` matches against the path with its filename repeated in front, `buz.ts\0foo/buz.ts`, so a query can name the filename first and the directories after it, and every in-order query still matches. A filename hit also starts earlier in that string, so it outranks an equally tight directory hit; a tight directory hit still beats a scattered filename one. A query starting with `^` matches the bare path instead, so `^lua/` still anchors to the start of the path.

mini.pick highlights a row by re-running its in-order match on the path it shows, which finds nothing for a filename-first hit, so the picker's `show` highlights those itself.

## Long paths

`files`, `buffers`, and `oldfiles` draw their rows through `render.show_paths`. A path too wide for the list has the middle of its directories concealed behind `…`, so the filename stays whole:

```text
󰘦 managed/priva…/Packages/User/Preferences.sublime-settings
```

A filename too long to fit beside any directory keeps its end instead. Concealing the text rather than shortening it leaves mini.pick's match highlights on the characters they mark; a match inside the hidden span is hidden with it.

## The live grep

`MiniPick.default_show` draws an rg hit as `path│lnum│col│text`, which repeats the path on every row of a file and starts the matched text three columns in:

```text
 lua/plugins/mini-pickers/render.lua│44│9│  local comment = vim.api.nvim…
 lua/plugins/mini-pickers/render.lua│61│11│    local comment = vim.api.n…
 lua/plugins/mini-pickers/outline.lua│33│3│  MiniPick.default_show(buf_i…
```

`grep/init.lua` keeps the items — they are the raw rg strings mini.pick parses for choosing and previewing — and changes only the drawing:

```text
󰢱 lua/plugins/mini-pickers/render.lua
  local comment = vim.api.nvim_get_hl(0, { name = "Comment" })      44
  local comment = vim.api.nvim_get_hl(0, { name = "Comment" })      61
󰢱 lua/plugins/mini-pickers/outline.lua
  MiniPick.default_show(buf_id, display, query)                     33
```

The header is the same `virt_lines_above` mark the outline's breadcrumb uses, with the same `render.reserve_trail_row` fix for the first row, and leading indentation is stripped from the text so a deeply nested match does not start off the right edge.

The preview marks the whole match. rg reports only where a hit starts, so `grep/init.lua` re-runs the query as a Vim very-magic regex from that column to find where it ends; characters only Vim treats as operators (`<>=@%&~`) are escaped first. A pattern Vim cannot compile or match there — inline flags, lookarounds — keeps mini.pick's one-character mark.

### Ranking

The picker runs rg itself, modeled on mini.pick's `grep_live`: every query change kills the previous rg and starts a new one, and items are set with `do_match = false`. mini.pick buffers rg's whole output before setting items, so `grep/rank.lua` can rank all of it at no cost to streaming.

Ranking demotes the files you are probably not looking for. It moves whole files, keeping each file's hits in rg's order, so one header still covers a whole file. Files sort by tier, then by the sort mode, then by path:

- **Tier 1:** implementation and config.
- **Tier 2:** tests, such as `tests/`, `*_spec.*`, and `test_*.py`.
- **Tier 3:** lockfiles, build output, and local dependencies, such as `go.sum`, `dist/`, and `.venv/`.

The patterns sit in `M.TIERS` at the top of `grep/rank.lua`. Add to them there; there is no user config.

### Keys and saved state

| Key     | Does                                                                                   |
| ------- | -------------------------------------------------------------------------------------- |
| `<M-x>` | Excludes a path. The input starts on the current hit's directory; trim it or type any file or directory. |
| `<M-o>` | Searches only a path, with the same input.                                             |
| `<M-f>` | Lists the filters; choosing one removes it and reopens the grep on the same query.     |
| `<M-t>` | Cycles the sort: path, nearest to the file you opened from, most hits, recently used.  |
| `<M-u>` | Also searches paths rg ignores (`--no-ignore`, still skipping `.git`).                 |
| `<M-r>` | Resets filters, sort, ignored, and the regex method.                                   |
| `<C-e>` | Switches between regex and plain, as in mini.pick.                                     |

Filters, sort, ignored, method, and the last query are saved JSON-encoded in `vim.g.GrepLiveState` (`grep/state.lua`). The name is uppercase, so `:mksession` saves it and the state lasts as long as the project's session. Filters are stored relative to Neovim's cwd and rebased onto the picker's cwd, so the scoped `pick_in` grep keeps the filters inside its directory. Excludes become anchored `!` globs. Includes become path arguments after the pattern rather than globs, since a positive `--glob` overrides `.gitignore` beneath it; a scoped grep's own glob still narrows them.

Saved state shows on the borders. The list footer, which mini.pick builds from the source name, lists only what differs from the defaults, such as `−docs/ +lua/ nearest first`. mini.pick draws that footer in one highlight group, so the `−` and `+` signs carry the meaning without color. The keybar sits on the right of the preview's bottom border.

The picker reopens on the last query, drawn selected: the next printable key or a terminal paste replaces it, `<BS>` or `<C-w>` clears it, and `<Left>` or `<Right>` keep it for editing. mini.pick's prompt has no selection, so `grep/init.lua` emulates one with a `MiniPickPrompt:Visual` entry in the list window's `'winhighlight'`, a listener on the keys mini.pick reads (`keys.lua`), and a `vim.paste` wrapper.

## The outline

`vim.lsp.util.symbols_to_items` recurses into a `DocumentSymbol`'s `children` and appends them to one flat list, discarding the nesting. `MiniExtra.pickers.lsp` routes through it, so the outline requests `textDocument/documentSymbol` itself and walks the response in `symbols.lua`, where every item picks up the tree position it came from.

It renders in two modes.

**Idle** — document order, with tree connectors as inline virtual text:

```text
󰊕 make_symbol_show                                Function
└─󰊕 <anonymous>                                   Function
  ├─󰀫 rows                                        Variable
  └─󰀫 annotation                                  Variable
```

**Searching** — a query reorders rows by fuzzy score, which would leave the connectors describing a tree no longer on screen. They give way to a dim italic breadcrumb printed above each hit, so a deeply nested match costs no indentation:

```text
󰊕 kind_label_hl                                   Function
make_symbol_show › return
  󰀫 kind                                          Variable
  󰀫 kinds                                         Variable
```

The trail is a **virtual** line. mini.pick maps one item to one buffer line by position (`H.picker_set_lines`), so a real line would break selection; virtual ones also get the full window width, which is why the trail rarely needs trimming. Consecutive hits sharing a trail print it once.

One wrinkle comes with that: Neovim clips a `virt_lines_above` mark on the window's **topline**. The line counts toward the layout — `nvim_win_text_height` includes it — but there is no display row above the first line to draw it into, so the trail above the *first* result silently goes missing while every other one renders. `render.reserve_trail_row` fixes it by setting `topfill`, the mechanism that reserves that row. It has to run **synchronously, on every render, after `MiniPick.default_show`**: rewriting the buffer's lines (`nvim_buf_set_lines`) drops `topfill` back to `0`, and mini.pick draws the frame as soon as `source.show` returns. Deferring it lets that frame paint the whole list a row higher, then jump back — a stutter on every move.

Screen-level behaviour like this is invisible to the headless test suite, which can only assert `topfill`. To check what actually renders, drive `outline._show` through `MiniPick.start` inside a real pty and read the grid back with `screenstring()`.

## Layout

| File            | Holds                                                                    |
| --------------- | ------------------------------------------------------------------------ |
| `init.lua`      | `setup()` — registry entries and the `lsp` scope dispatch.               |
| `files.lua`     | The `rg` invocation and `M.extra`, the ignored paths added back to it.   |
| `grep/init.lua` | The live grep picker: its rg runs, keys, selected query, and file-header renderer. |
| `grep/rank.lua` | The tier patterns and the sort modes that order the grep's files.       |
| `grep/state.lua` | The grep's saved state, its rg globs and command, and its footer label. |
| `grep/selection.lua` | What each key does to the grep's selected query.                    |
| `symbols.lua`   | Flattening a document-symbol tree into items carrying `guides`/`crumb`.  |
| `outline.lua`   | The document-symbol picker and its two-mode renderer.                    |
| `workspace.lua` | Workspace symbol `show`/`match`.                                         |
| `locations.lua` | `show`/`match` for references, definitions, and the other location lists. |
| `kinds.lua`     | Which symbol kinds count as outline entries, per filetype.               |
| `render.lua`    | The extmark namespace, the lazily-built highlight groups, and `show_paths`. |
| `preview.lua`   | The side preview float, the list/preview split, and `attach`, which keeps any picker's preview float on its current item. |
| `git.lua`       | `git_blame_line`.                                                        |
| `keys.lua`      | `install`, which wraps `getcharstr()` so `preview.lua` and `grep/` see each key mini.pick reads while a picker is open. |

Submodules are required on first use, so opening `:Pick files` never loads the LSP or git code.

## Notes

- **Kind filtering** (`kinds.lua`) exists because servers emit a symbol per table key — without it a Lua outline is mostly `[1]`, `[2]`, and `desc`. Data filetypes (`toml`, `json`, `yaml`, `markdown`) are exempt, since there `Object`/`Array`/`String` *are* the structure. aerial.nvim's sidebar (`<leader>jo`) filters by the same rule, so it lists what `<leader>ji` does.
- **Italics** on the breadcrumb come from `MiniPickSymbolCrumb`. Terminals whose font ships Oblique rather than Italic faces render it upright; that is a font-matching issue, not a highlight one.
- Servers answering with flat `SymbolInformation[]` instead of `DocumentSymbol[]` have no `children`; the outline degrades to a flat list and takes its breadcrumb from `containerName`.

## Tests

```sh
mise run test
```

Specs live in `tests/mini-pickers/`, covering the tree walk, breadcrumb fitting, and per-filetype kind selection.
