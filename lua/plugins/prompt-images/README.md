# prompt-images

Pastes images into the prompt Claude Code (`Ctrl+G`) or OpenCode (`/editor`) opens in
Neovim, so they reach the agent without switching back to its own prompt box.

## Usage

Press Cmd+V with an image on the clipboard. Rex saves the image to a file and pastes its
path; in an agent prompt, the path lands as an `@` mention instead:

```text
What's wrong with this layout? @/var/folders/…/T/rex-clipboard-1A2B….png
```

On another machine's Rex, the image is uploaded there first, and the mention names it there.

A path with a space is quoted, as `@"/Users/me/My Pictures/shot.png"`.
Dragging an image file onto the terminal pastes its path too, so it works the same way.

| Key | Mode | Does |
| --- | --- | --- |
| `<C-v>` | Insert | Saves the clipboard's image as a PNG under `$TMPDIR` and pastes a mention of it. |

`<C-v>` is for terminals other than Rex, which paste nothing when the clipboard holds only
an image. Claude Code uses the same key for pasting images into its own prompt.

## How the agents read the mentions

- **Claude Code** attaches an `@` mention of an image file itself, quoted or not.
- **OpenCode** attaches only mentions picked from its own menu. The dotfiles'
  `image-mentions` server plugin attaches the rest, quoted or not.

## Design choices

- A prompt buffer is whatever agentcomplete.nvim's detectors recognize, so the plugin
  changes nothing in any other buffer: a pasted path stays a path.
- Only a paste that is a single absolute path to an existing `.png`, `.jpg`, `.jpeg`,
  `.gif`, or `.webp` file becomes a mention. The quotes or backslash escapes a terminal
  adds around a path are removed first.
- A space follows the mention. A prompt that ends in one leaves OpenCode's file menu open,
  and the menu takes Enter.
- An image uploaded to the editor's own Rex pane is copied to `$TMPDIR`, and the mention
  names the copy. Rex deletes a pane's uploads when the pane closes, so an editor in a pane
  of its own, such as a float, would take the image with it before the agent reads the prompt.
- That copy and the image `<C-v>` saves go in `$TMPDIR`, not `vim.fn.tempname()`: Neovim
  deletes its temp directory when it exits, before the agent reads the prompt.

## Limitations

- macOS only: `<C-v>` reads the clipboard with `osascript`.
- `<C-v>` reads the clipboard of the machine Neovim runs on. From a Rex client on another
  machine, use Cmd+V, which uploads the image first.
- A paste of several paths at once pastes them as text.
