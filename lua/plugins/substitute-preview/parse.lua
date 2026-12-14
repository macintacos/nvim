-- Reads a `:substitute` command line into what the preview shows.

local M = {}

---@class substitute-preview.Args
---@field pattern string
---@field replacement string? Unset until the delimiter after the pattern is typed.
---@field flags string
---@field count integer? The count typed after the flags, when 1 or more.

---@class substitute-preview.Change
---@field col integer 0-indexed byte where the match starts.
---@field end_col integer Byte past its end.
---@field text string? The replacement, unset when previewing matches only.

-- Wrap each match in the marked copies of a line that `changes` reads back.
-- Control bytes, which source lines almost never hold; a line that holds one previews wrongly.
local OPEN, CLOSE = "\1", "\2"

---The arguments of the substitute in `cmdline` as typed. nvim_parse_cmd splits
---them at whitespace, `args`, and doesn't say where they start, so take the
---tail of `cmdline` that splits back into exactly `args`.
---@param cmdline string
---@param args string[]
---@return string?
function M.arguments(cmdline, args)
  local first = args[1]
  if not first then
    return nil
  end
  local from = cmdline:find(first, 1, true)
  while from do
    local tail = cmdline:sub(from)
    if vim.deep_equal(vim.split(tail, "%s+", { trimempty = true }), args) then
      return tail
    end
    from = cmdline:find(first, from + 1, true)
  end
end

---Where the `[...]` collection whose body starts at `i` closes, or nil when it
---never does. Ports Vim's skip_anyof().
---@param s string
---@param i integer
---@return integer?
local function collection_end(s, i)
  if s:sub(i, i) == "^" then
    i = i + 1
  end
  if s:find("^[%]%-]", i) then
    i = i + 1
  end
  while i <= #s and s:sub(i, i) ~= "]" do
    local char = s:sub(i, i)
    if char == "-" then
      i = i + (s:find("^.[^%]]", i) and 2 or 1)
    elseif s:find("^\\[%]%^%-n\\rtebdoxuU]", i) then
      i = i + 2
    else
      local element_end = select(2, s:find("^%[:%a+:%]", i))
        or select(2, s:find("^%[=.=%]", i))
        or select(2, s:find("^%[%..%.%]", i))
      i = (element_end or i) + 1
    end
  end
  return i <= #s and i or nil
end

---Where the pattern that starts at `i` ends at an unescaped `delimiter`, or nil
---when it runs to the end of `s`. Ports Vim's skip_regexp(): a delimiter inside
---a collection belongs to the pattern.
---@param s string
---@param i integer
---@param delimiter string
---@return integer?
local function pattern_end(s, i, delimiter)
  local magic = true
  while i <= #s do
    local char, next_char = s:sub(i, i), s:sub(i + 1, i + 1)
    if char == delimiter then
      return i
    end
    -- After a nomagic `\[`, Vim starts the body at the `[` itself.
    if (char == "[" and magic) or (char == "\\" and next_char == "[" and not magic) then
      local close = collection_end(s, i + 1)
      if not close then
        return nil
      end
      i = close + 1
    elseif char == "\\" then
      if next_char == "v" then
        magic = true
      elseif next_char == "V" then
        magic = false
      end
      i = i + 2
    else
      i = i + 1
    end
  end
end

---Split `:s` arguments such as `/foo/bar/g 3` at their unescaped delimiters, or
---return nil when the first character can't delimit a pattern.
---@param args string
---@return substitute-preview.Args?
function M.args(args)
  local delimiter = args:sub(1, 1)
  if delimiter == "" or delimiter:find('[%w%s\\"|]') then
    return nil
  end

  local stop = pattern_end(args, 2, delimiter)
  if not stop then
    return { pattern = args:sub(2), flags = "" }
  end
  local pattern = args:sub(2, stop - 1)

  local from, i = stop + 1, stop + 1
  while i <= #args and args:sub(i, i) ~= delimiter do
    i = i + (args:sub(i, i) == "\\" and 2 or 1)
  end
  if i > #args then
    return { pattern = pattern, replacement = args:sub(from), flags = "" }
  end

  local flags, digits = args:sub(i + 1):match("^([&cegiInp#lr]*)%s*(%d*)")
  local count = tonumber(digits) --[[@as integer?]]
  return {
    pattern = pattern,
    replacement = args:sub(from, i - 1),
    flags = flags or "",
    count = count and count > 0 and count or nil,
  }
end

-- What a single line can't evaluate: atoms that read the buffer position, and
-- atoms that match across lines.
local UNPREVIEWABLE = {
  "^\\%%[V#^$]",
  "^\\%%[<>]?'.",
  "^\\%%[<>]?[%d.]+[lcv]",
  "^\\n",
  "^\\_.",
}

---The first atom in `pattern`, as typed, that a single line can't evaluate:
---one that reads the buffer position, or one that matches across lines.
---@param pattern string
---@return string?
function M.unpreviewable(pattern)
  local i = pattern:find("\\", 1, true)
  while i do
    for _, atom in ipairs(UNPREVIEWABLE) do
      local found = pattern:match(atom, i)
      if found then
        return found
      end
    end
    i = pattern:find("\\", i + 2, true)
  end
end

---`pattern` with its case sensitivity spelled out, as the `i` and `I` flags,
---'ignorecase', and 'smartcase' decide it for `:s`. A typed `\c` or `\C` wins,
---so the pattern then comes back unchanged.
---@param pattern string
---@param flags string
---@param options { ignorecase: boolean, smartcase: boolean }
---@return string
function M.regex(pattern, flags, options)
  for escape in pattern:gmatch("\\.") do
    if escape == "\\c" or escape == "\\C" then
      return pattern
    end
  end
  local bare = pattern:gsub("\\[%%_]?.", "")
  local ignore_case = options.ignorecase and not (options.smartcase and vim.fn.tolower(bare) ~= bare)
  if flags:find("i", 1, true) then
    ignore_case = true
  elseif flags:find("I", 1, true) then
    ignore_case = false
  end
  return (ignore_case and "\\c" or "\\C") .. pattern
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
---replacement is typed, under the `n` flag, which only counts, for a `\=`
---expression, which the preview won't run on every keystroke, and for an
---unescaped `~`, the previous replacement, which substitute() leaves literal.
---@param args substitute-preview.Args
---@return string?
function M.replacement(args)
  local replacement = args.replacement or ""
  if
    args.flags:find("n", 1, true)
    or vim.startswith(replacement, "\\=")
    or replacement:gsub("\\.", ""):find("~", 1, true)
  then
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
