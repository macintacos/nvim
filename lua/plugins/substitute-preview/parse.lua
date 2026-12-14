-- Reads a `:substitute` command line into what the preview shows.

local M = {}

---@class substitute-preview.Args
---@field pattern string
---@field replacement string? Unset until the delimiter after the pattern is typed.
---@field flags string

---@class substitute-preview.Change
---@field col integer 0-indexed byte where the match starts.
---@field end_col integer Byte past its end.
---@field text string? The replacement, unset when previewing matches only.

-- Wrap each match in the marked copies of a line that `changes` reads back.
-- Control bytes, so no typed pattern or line of code collides with them.
local OPEN, CLOSE = "\1", "\2"

---The arguments of the substitute in `cmdline` as typed. nvim_parse_cmd splits
---them at whitespace and doesn't say where they start, so look for its first
---argument, `first`, just after a name that abbreviates `substitute`.
---@param cmdline string
---@param first string
---@return string?
function M.arguments(cmdline, first)
  local from = cmdline:find(first, 1, true)
  while from do
    local name = cmdline:sub(1, from - 1):match("(%a+)%s*$")
    if name and vim.startswith("substitute", name) then
      return cmdline:sub(from)
    end
    from = cmdline:find(first, from + 1, true)
  end
end

---Split `:s` arguments such as `/foo/bar/g` at their unescaped delimiters, or
---return nil when the first character can't delimit a pattern.
---@param args string
---@return substitute-preview.Args?
function M.args(args)
  local delimiter = args:sub(1, 1)
  if delimiter == "" or delimiter:find('[%w%s\\"|]') then
    return nil
  end
  ---@type string[]
  local parts = {}
  local from, i = 2, 2
  while i <= #args and #parts < 2 do
    local char = args:sub(i, i)
    if char == "\\" then
      i = i + 1
    elseif char == delimiter then
      parts[#parts + 1] = args:sub(from, i - 1)
      from = i + 1
    end
    i = i + 1
  end
  local pattern, replacement = parts[1], parts[2]
  if not pattern then
    return { pattern = args:sub(from), flags = "" }
  end
  if not replacement then
    return { pattern = pattern, replacement = args:sub(from), flags = "" }
  end
  return { pattern = pattern, replacement = replacement, flags = args:sub(from):match("^[&cegiInp#lr]*") or "" }
end

---`pattern` with its case sensitivity spelled out, as the `i` and `I` flags,
---'ignorecase', and 'smartcase' decide it for `:s`.
---@param pattern string
---@param flags string
---@param options { ignorecase: boolean, smartcase: boolean }
---@return string
function M.regex(pattern, flags, options)
  local ignore = options.ignorecase and not (options.smartcase and pattern:gsub("\\.", ""):find("%u"))
  if flags:find("i", 1, true) then
    ignore = true
  elseif flags:find("I", 1, true) then
    ignore = false
  end
  return (ignore and "\\c" or "\\C") .. pattern
end

---Whether the substitute changes every match on a line: each `g` flag toggles
---it, starting from 'gdefault'.
---@param flags string
---@param gdefault boolean
---@return boolean
function M.is_global(flags, gdefault)
  local _, count = flags:gsub("g", "")
  return (count % 2 == 1) ~= gdefault
end

---The replacement to preview, or nil to show only the matches: until the
---replacement is typed, under the `n` flag, which only counts, and for a `\=`
---expression, which the preview won't run on every keystroke.
---@param args substitute-preview.Args
---@return string?
function M.replacement(args)
  if args.flags:find("n", 1, true) or vim.startswith(args.replacement or "", "\\=") then
    return nil
  end
  return args.replacement
end

---Each run between OPEN and CLOSE in `marked`, and where it starts once the
---marks are taken out.
---@param marked string
---@return { col: integer, text: string }[]
local function runs(marked)
  local found, from = {}, 1
  local start = marked:find(OPEN, from, true)
  while start do
    local stop = assert(marked:find(CLOSE, start + 1, true), "every match is closed")
    found[#found + 1] = { col = start - 1 - 2 * #found, text = marked:sub(start + 1, stop - 1) }
    from = stop + 1
    start = marked:find(OPEN, from, true)
  end
  return found
end

---What the substitute changes on `line`. Vim's own substitute() finds the
---matches and expands the replacement, so `&`, `\1`, and `\u` mean what they
---mean to `:s`. Raises on a pattern Vim can't compile.
---@param line string
---@param regex string The pattern, case already spelled out.
---@param replacement string? Nil to find the matches only.
---@param global boolean
---@return substitute-preview.Change[]
function M.changes(line, regex, replacement, global)
  local flags = global and "g" or ""
  local matches = runs(vim.fn.substitute(line, regex, OPEN .. "\\0" .. CLOSE, flags))
  local texts = replacement and runs(vim.fn.substitute(line, regex, OPEN .. replacement .. CLOSE, flags)) or {}
  local changes = {}
  for i, match in ipairs(matches) do
    changes[i] = { col = match.col, end_col = match.col + #match.text, text = texts[i] and texts[i].text }
  end
  return changes
end

return M
