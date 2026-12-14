# substitute-preview

While you type a `:substitute`, a float across the foot of the editor lists every line it
will change, in the file's own colors. It replaces the split window `'inccommand'` opens.
Neovim draws that split as a plain buffer it gives no way to color, and the split never
shows the text a substitute removes.

![Neovim with ":'<,'>s/src/source/g" typed: a float titled "5 matches on 5 lines", across
the foot of the editor, lists the lines it changes, each "src" struck through on a red band
and followed by "source" on a green band](../../../assets/substitute-preview.png)

## The float

Each row is one changed line: its line number in the file and the statuscolumn's `▏`,
then the line as code, with each match struck through on a red band and its replacement
after it in bold on a green band. In the screenshot above, `src` is struck through and
`source` follows it. The replacement takes the color the match had, so a renamed variable
still reads as a variable. A `\r` in the replacement, which breaks the line, shows as `⏎`.
A `\n`, which `:s` writes as a NUL, shows as `^@`.

The title counts the matches and the lines they sit on. The float shows up to 20 changed
lines at once, or fewer in an editor too short to fit them. Its footer counts every
changed line that doesn't fit, including lines that long rows push out by wrapping.
A scan that runs past 50 ms on one keystroke stops there, and the title and footer show
what it found as lower bounds, such as `1000+ matches on 1000+ lines`.

When nothing in the range matches, the float says `No matches in lines 6–18`. When Vim
can't compile the pattern, it shows Vim's error instead, such as `E54: Unmatched \(`, until
the pattern compiles.

## When it shows

The float opens for any `:s` with a pattern, over any range: a visual selection's `'<,'>`,
`%`, a line range, a mark range such as `'a,'b`, or the cursor's line. A count after the
flags, as in `:s/a/b/ 3`, applies the way `:s` applies it. A typed `\c` or `\C` decides
case, as it does for `:s`. The float closes when you run or cancel the command, or
when the command line stops being a substitute.

Some substitutes preview only the matches, in bold on the band a search match takes:

- until you type the delimiter after the pattern;
- under the `n` flag, which only counts matches;
- for a `\=` replacement, since the preview won't run an expression on every keystroke;
- for a replacement holding an unescaped `~`, since `substitute()` can't see the previous
  replacement `:s` would put there.

An empty pattern, as in `:s//new/`, previews the last search, the way `:s` runs it.

`'inccommand'` stays on as `nosplit`, so the buffer still shows the change in place. The
float also lists the changed lines scrolled out of view.

## Limits

The preview runs `substitute()` on one line at a time, so it can't check a pattern that
holds a position atom (`\%V`, `\%#`, `\%'m`, `\%23l`, …) or a multi-line atom (`\n`,
`\_s`, …). For such a pattern the float shows a message, such as `\%V can't be previewed`,
instead of rows. The buffer's own `'inccommand'` preview still shows the change.

The preview marks matches with the bytes `0x01` and `0x02`, so a line that already holds
either byte can preview wrongly.

Rows take tree-sitter's colors only. A filetype without a parser shows plain text, and LSP
semantic-token colors don't carry over.

Strikethrough needs a terminfo entry with `smxx`. Neovim under `TERM=xterm-256color` never
draws it, so there the bands and the bold replacement mark the change alone.

## How it works

`parse.lua` reads the command line. `nvim_parse_cmd` resolves the range, but it splits the
arguments at whitespace, so the plugin reads them as typed from the line itself. It finds
the pattern's closing delimiter the way Vim does, skipping one inside `[...]`. It runs
Vim's own `substitute()` on each line twice, once wrapping each match in marker bytes and
once wrapping each replacement. The markers show where each match sits and what replaces
it. Because Vim does the substituting, `&`, `\1`, and `\u` mean what they mean to `:s`.

`lua/helpers/treesitter.lua` reads the colors tree-sitter gives the source lines, through the same
highlights queries and priorities Neovim's highlighter uses, and `init.lua` lays them over
the copied lines as extmarks.

## Setup

Wired up in `plugin/local/substitute-preview.lua`. `setup()` takes no options. Three
highlight groups, set in `lua/config/highlights.lua`, color the marks:
`SubstitutePreviewMatch` a match previewed alone, `SubstitutePreviewDelete` a match about
to be replaced, and `SubstitutePreviewAdd` its replacement.

## Tests

`tests/substitute-preview/parse_spec.lua` covers reading the command line and finding each
line's changes. `tests/substitute-preview/init_spec.lua` covers the float's rows, marks,
and colors, and its empty and error states. `tests/helpers/treesitter_spec.lua`
covers the colors falling back to plain text when a query fails. Run them with
`mise run test tests/substitute-preview`.
