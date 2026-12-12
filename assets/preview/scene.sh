# shellcheck shell=bash disable=SC2154 # $session, $block and $sock come from the task.
# What assets/preview.gif shows: a small refactor of the gotoline plugin, from the
# shell prompt to a commit. Sourced by .mise/tasks/preview, which sets $session,
# $block and $sock (Neovim's RPC address) and records while `scene` runs.
#
# Keys go in as raw input, never as a paste, which Neovim would insert as text.

# The block keys go to: Neovim's, or a pane floating over it.
target=$block

focused_block() { rex session inspect "$session" --json | jq -r '.windows[0].focused_block_id'; }

key() { rex send-key -s "$session" -b "$target" "$@"; }

# One keystroke of text, at a typist's uneven pace.
stroke() {
	rex send -s "$session" -b "$target" "$1"
	case $1 in
	' ') sleep "0.$((RANDOM % 10 + 10))" ;;
	*) sleep "0.0$((RANDOM % 8 + 2))" ;;
	esac
}

type_text() {
	local text=$1 i
	for ((i = 0; i < ${#text}; i++)); do
		stroke "${text:i:1}"
	done
}

# <leader> then each key, slowly enough for which-key's breadcrumbs to show.
leader() {
	key space
	sleep 0.5
	local k
	for k in "$@"; do
		stroke "$k"
		sleep 0.35
	done
}

# Waits up to 10s for a Lua expression to be truthy in the recorded Neovim.
until_lua() {
	local i
	for ((i = 0; i < 40; i++)); do
		[[ $(nvim --server "$sock" --remote-expr "luaeval(\"($1) and 1 or 0\")" 2>/dev/null) == 1 ]] && return
		sleep 0.25
	done
	echo "preview: timed out waiting for: $1" >&2
	exit 1
}

# Waits up to 30s for text on the session's focused terminal.
until_screen() {
	local i
	for ((i = 0; i < 120; i++)); do
		rex capture -s "$session" 2>/dev/null | grep -q -- "$1" && return
		sleep 0.25
	done
	echo "preview: timed out waiting for the screen to show: $1" >&2
	exit 1
}

editing() { until_lua "vim.fn.expand('%:t') == '$1'"; }
floating() { until_lua "vim.iter(vim.api.nvim_list_wins()):any(function(w) return vim.api.nvim_win_get_config(w).relative ~= '' end)"; }

scene() {
	sleep 1

	# Neovim opens on the README.
	type_text nvim
	key enter
	editing README.md
	# ponytail: mise-tasks reads $REX_SESSION, which Rex no longer exports. Drop this once it reads $REX_BLOCK.
	nvim --server "$sock" --remote-send "<Cmd>lua vim.env.REX_SESSION = '$session'<CR>"
	sleep 2.5

	# gl: GoToLine fuzzy-finds the parser, previews it, and jumps to line 31.
	stroke g
	stroke l
	floating
	sleep 0.6
	type_text parse.lua
	sleep 0.9
	type_text :31
	sleep 1.4
	key enter
	editing parse.lua
	until_lua "#vim.lsp.get_clients({ bufnr = 0, name = 'emmylua_ls' }) > 0"
	sleep 1.2

	# Swap the hand-rolled rtrim for vim.trim: <Tab> picks it from blink's menu.
	stroke f
	stroke r
	sleep 0.5
	stroke c
	stroke f
	stroke ')'
	sleep 0.4
	type_text vim.tri
	sleep 1.2
	key tab
	sleep 0.7
	key enter
	sleep 0.5
	type_text 'prompt_text or "'
	sleep 0.2
	stroke '"'
	sleep 0.5
	key escape
	sleep 1.5

	# <leader>ji: the symbol tree, down to rtrim, which nothing calls now.
	leader j i
	floating
	sleep 0.5
	type_text rtrim
	sleep 0.8
	key enter
	sleep 2

	# Delete it with its annotations, then save, which formats.
	stroke k
	stroke k
	sleep 0.3
	stroke V
	for _ in 1 2 3 4 5; do
		sleep 0.12
		stroke j
	done
	sleep 0.5
	stroke d
	sleep 0.8
	leader f s
	sleep 1.2

	# <leader>sp: grep the project for other callers of vim.trim.
	leader s p
	floating
	sleep 0.4
	type_text vim.trim
	sleep 2.5
	key escape
	sleep 0.8

	# <leader>gp: the changeset sidebar; ]h previews each change.
	leader g p
	sleep 2
	type_text ']h'
	sleep 1.3
	type_text ']h'
	sleep 1.3
	type_text ']h'
	sleep 1.3
	leader g p
	sleep 1

	# <leader>pt: run the gotoline specs in a floating Rex pane; <S-CR> asks for arguments.
	leader p t
	floating
	sleep 0.6
	type_text test
	sleep 1.2
	key shift+enter
	sleep 0.6
	type_text tests/gotoline
	sleep 0.5
	key enter
	until_screen 'Press Enter'
	sleep 2.5
	target=$(focused_block)
	key enter
	target=$block
	sleep 1

	# ctrl+b g: Rex's lazygit surface over Neovim, to stage and commit the change.
	rex "do" -s "$session" -b "$block" surface kind=lazygit >/dev/null
	sleep 2.5
	target=$(focused_block)
	key space
	sleep 0.8
	stroke c
	sleep 0.8
	type_text 'refactor(gotoline): trim prompts with vim.trim'
	sleep 0.6
	key enter
	sleep 2
	stroke q
	target=$block
	sleep 2
}
