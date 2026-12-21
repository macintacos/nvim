# wrk-refs

Typing `@@` in insert mode in a Markdown buffer opens a picker over your wrk tasks. Its
keys put a task's ticket, ticket URL, wrk ID, title, or one of its criteria where the `@@`
was, and copy the same text to the clipboard.

## Usage

Inside a fenced or indented code block or an inline code span, `@@` types as plain text.
The trigger works in every Markdown buffer, including the prompt Claude Code or OpenCode
opens in Neovim.

The list shows the current repo's tasks first, then a `── Other repos ───` rule, then
every other repo's tasks, each group newest first. Each row starts with the task's state
icon, then its ticket, such as `EXC-2768`, and its goal. Tasks from other repos name
their repo on the right. Outside a git repo, every task counts as the current repo's, so
the rule doesn't show.

A preview of the highlighted task sits beside the list when the editor is wide enough, and
above it otherwise. It opens with the goal, the state, the ticket and wrk ID, the repo and
branch, and the focus. Once wrk answers, it adds the task's criteria, refs, relations, and
comments, and leaves out a section with none.

## Keys

The picker opens in insert mode, where every key types into the query.

| Key | Does |
| --- | --- |
| `<Tab>`, `<S-Tab>` | Moves down or up the list. |
| `<CR>` | Switches to normal mode. |
| `<Esc>` | Closes the picker. |

In normal mode, the letter keys act on the highlighted task. Each key that inserts
replaces the `@@` with its text, leaves the cursor after it in insert mode, and copies the
text to the clipboard.

| Key | Does |
| --- | --- |
| `j`, `k`, `<Tab>`, `<S-Tab>` | Moves down or up the list. |
| `J`, `K` | Scrolls the preview down or up a line. |
| `<CR>` | Inserts the ticket, such as `EXC-2768`, or the wrk ID when the task has no ticket. |
| `t` | Inserts the task's title. |
| `w` | Inserts the wrk ID. |
| `u` | Inserts the ticket's URL. |
| `m` | Inserts a Markdown link to the ticket, such as `[EXC-2768](https://linear.app/…)`. |
| `c` | Opens the task's criteria (see [Criteria](#criteria)). |
| `i` | Goes back to insert mode. |
| `q`, `<Esc>` | Closes the picker. |

The prompt shows the mode: a green prefix and a caret in insert mode, and a purple prefix
with no caret in normal mode. The keybar on the preview's bottom border lists the current
mode's keys.

## Criteria

`c` opens a second picker over the highlighted task's criteria, numbered in order, each
marked met or not. Its preview shows the whole criterion and its ID. It has the same two
modes, and its keys move and scroll as the task picker's do, with these differences:

| Key | Does |
| --- | --- |
| `<CR>` | In normal mode, inserts a reference to the criterion. |
| `t` | In normal mode, inserts the criterion's text. |
| `q`, `<Esc>` | Goes back to the task picker, on the same task, in normal mode. `<Esc>` does so from either mode. |

The reference names the task and the criterion's ID, so an agent can find it. It reads
`<task> criterion <ID>`, such as `linear:EXC-2768 criterion 01MACTFSDADTKQ78E9QYVZ2H3K`,
where the task is its ticket key with the tracker in front, as wrk stores it, or its wrk
ID when it has no ticket. `wrk show <task> --json` lists the task's criteria with their
IDs.

## How it talks to wrk

The picker gets everything from the `wrk` CLI, which asks wrk's server. When it opens, it
runs `wrk find --json` twice at once, once for the current repo and once for every repo.
Both list tasks in every state, from every machine. It runs `wrk show --json` for a task
in the background the first time the preview reaches it, and keeps the answer until the
picker closes. wrk builds the ticket URLs from each task's key, so the picker holds no
tracker addresses of its own.

Previewing a task leaves its comments unread, so they still wake the agent working on it.
A Neovim opened as an agent's prompt editor inherits the agent's `CLAUDE_CODE_SESSION_ID`,
and `wrk show` of that session's own task marks its comments read. The picker runs `wrk`
without that variable or `WRK_SESSION`.

## Limitations

- The picker needs `wrk` on the `PATH` and its server running. When `wrk find` fails, the
  picker doesn't open, and a notification gives wrk's message.
- `u` and `m` need each task's `url` in `wrk find --json`, and `c` needs `criteria` in
  `wrk show --json`. A wrk that leaves them out gets a warning that the task has no ticket
  URL or no criteria.
- The list loads once each time the picker opens, so tasks wrk adds while it's open don't
  show until you open it again.
- Closing the picker leaves the `@@` in place.
