# multicursor

Keys for Neovim's built-in multicursor (`:h multicursor`), laid out the way [multicursor.nvim](https://github.com/jake-stewart/multicursor.nvim) laid them out. The cursors are extmarks in the `nvim.multicursor` namespace (`:h mcursor-api`).

Every key that adds a cursor leaves one where the primary cursor stands, moves the primary on, and turns `'follow'` on. With `'follow'` on, later motions and edits move every cursor, not just the primary. `<C-q>` toggles a cursor with the built-in `Q`, which turns `'follow'` off; `<Esc>` turns it back on. Extra cursors look like the primary: `MCursor` links to `Cursor`.

## Keys

`,` is the local leader.

| Mode | Key | What it does |
| --- | --- | --- |
| Normal | `<C-j>` / `<C-S-j>` | Add a cursor, then move the primary down to the next line that reaches its column. Takes a count. |
| Normal | `<C-k>` / `<C-S-k>` | The same, moving up. |
| Normal | `<C-n>` / `gn` / `gb` | Add a cursor on the word under the cursor, then move the primary to the next whole-word match. On a non-keyword character it matches that character, and on an empty line, the next empty line. Takes a count. |
| Normal | `<C-S-n>` / `gN` | The same, moving to the previous match. |
| Normal | `gA` / `gB` | Add a cursor on every match of the word, character, or empty line under the cursor. |
| Visual | `<C-n>` / `gn` / `gb` | Add a cursor at the start of the selection, then select the next match of the selected text. Type an operator such as `c` next, and it acts on each cursor's own match. |
| Visual | `<C-S-n>` / `gN` | The same, selecting the previous match. |
| Visual | `gA` / `gB` | Select every match of the selected text, each with its own cursor. |
| Visual | `I` | Insert at the start of each selected line. In a block, insert at the block's left edge. |
| Visual | `A` | Append at the end of each selected line. In a block, append at the block's right edge. |
| Normal | `<C-q>` | Toggle a cursor where the primary stands. |
| Visual | `<C-q>` | Leave Visual mode, then toggle a cursor. |
| Normal | `<C-LeftMouse>` | Open the link or path under the mouse. Anywhere else, toggle a cursor at the click and turn `'follow'` back on. |
| Normal | `<Left>` / `<Right>` | With cursors, move the primary to the previous or next cursor, leaving a cursor where it stood. Without cursors, move left or right, count included. |
| Normal | `,cd` | Remove the cursor at the primary's position, moving the primary to the next cursor. |
| Normal | `,ca` | Pad with spaces until each row's first cursor shares one display column, then each row's second, and so on. Rows already in line stay untouched. |
| Normal | `<Esc>` | With cursors, turn `'follow'` back on if a toggle turned it off, else clear the cursors. |

`,cd` and `,ca` do nothing without cursors. `<Esc>` is mapped in `lua/config/keymaps.lua`, and calls this plugin's `escape()`.

## Setup

`plugin/local/multicursor.lua` calls `require("plugins.multicursor").setup()`, which maps the keys above and keeps `MCursor` linked to `Cursor` across colorscheme changes. It takes no options.
