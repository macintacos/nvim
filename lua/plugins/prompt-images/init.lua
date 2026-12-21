---Turns images pasted into Claude Code's or OpenCode's prompt editor into `@` mentions,
---which the agent attaches as images when the prompt is sent.
local M = {}

---@type table<string, true>
local IMAGE_EXTENSIONS = { png = true, jpg = true, jpeg = true, gif = true, webp = true }

-- Writes the clipboard's image, converted to PNG, to the path given as the only argument.
local SAVE_CLIPBOARD_IMAGE = [[
on run argv
  set png to the clipboard as «class PNGf»
  set f to open for access POSIX file (item 1 of argv) with write permission
  write png to f
  close access f
end run]]

---The path a terminal pasted, without the quotes or backslash escapes it added.
---@param text string
---@return string
local function unquote(text)
  local quoted = text:match("^'(.*)'$") or text:match('^"(.*)"$')
  return quoted or (text:gsub("\\(.)", "%1"))
end

---The `@` mention for pasted text that is the absolute path of an image file, keeping
---the whitespace around it, or nil for any other text. A space follows a bare path: a
---prompt that ends in a mention leaves OpenCode's file menu open, and the menu takes Enter.
---@param text string
---@param resolve fun(path: string): string? The path to mention for a pasted one, or nil when it names no file.
---@return string?
function M._mention(text, resolve)
  local lead, body, trail = text:match("^(%s*)(.-)(%s*)$")
  ---@cast body -nil
  local path = unquote(body)
  local extension = path:match("^/.*%.(%w+)$")
  local image = extension and IMAGE_EXTENSIONS[extension:lower()] and resolve(path)
  if not image then
    return nil
  end

  local mention = image:find("%s") and ('@"%s"'):format(image) or "@" .. image
  return lead .. mention .. (trail == "" and " " or trail)
end

---@param path string
---@return boolean
local function is_file(path)
  local stat = vim.uv.fs_stat(path)
  return stat ~= nil and stat.type == "file"
end

---A new path for an image that has to outlast the editor.
---@param extension string
---@return string
local function lasting_path(extension)
  -- Not vim.fn.tempname(): Neovim deletes that directory on exit, before the agent reads it.
  return vim.fs.joinpath(vim.env.TMPDIR or "/tmp", ("nvim-clipboard-%d.%s"):format(vim.uv.hrtime(), extension))
end

---The path to mention for a pasted image, or nil when it names no file. An image that a
---remote Rex client uploaded to this pane is copied first: Rex deletes a pane's uploads as
---it closes, and an editor in a pane of its own closes before the agent reads the prompt.
---@param path string
---@return string?
local function resolve_image(path)
  if not is_file(path) then
    return nil
  end

  local pane = (vim.env.REX_BLOCK or ""):match("^block:(.+)$")
  if not (pane and path:find("/" .. pane .. "/", 1, true)) then
    return path
  end

  local copy = lasting_path(vim.fs.ext(path))
  local copied, err = vim.uv.fs_copyfile(path, copy)
  if not copied then
    vim.notify("The image will be gone once this pane closes: " .. err, vim.log.levels.WARN)
    return path
  end
  return copy
end

---Whether the buffer holds a prompt that Claude Code or OpenCode opened for editing.
---@param buf integer
---@return boolean
local function is_prompt(buf)
  return require("agentcomplete.detect").detect(buf) ~= nil
end

---Saves the clipboard's image to a temp file and pastes a mention of it, for terminals
---that paste nothing when the clipboard holds only an image.
local function paste_clipboard_image()
  local path = lasting_path("png")

  if vim.system({ "osascript", "-e", SAVE_CLIPBOARD_IMAGE, path }):wait().code ~= 0 then
    vim.notify("The clipboard holds no image", vim.log.levels.WARN)
    return
  end

  vim.api.nvim_paste("@" .. path .. " ", false, -1)
end

---Rewrites an image path pasted into an agent prompt as a mention, and maps `<C-v>` in
---those buffers to paste the clipboard's image.
function M.setup()
  local paste = vim.paste
  vim.paste = function(lines, phase)
    -- A pasted path is one line, perhaps followed by a newline.
    if phase == -1 and #lines <= 2 and is_prompt(vim.api.nvim_get_current_buf()) then
      local mention = M._mention(table.concat(lines, "\n"), resolve_image)
      if mention then
        lines = vim.split(mention, "\n")
      end
    end
    return paste(lines, phase)
  end

  -- Maps <C-v> in each agent prompt buffer, for terminals that paste nothing for an image.
  -- Fires on FileType markdown, which each prompt file sets as it opens.
  vim.api.nvim_create_autocmd("FileType", {
    group = vim.api.nvim_create_augroup("prompt-images", {}),
    pattern = "markdown",
    callback = function(args)
      if is_prompt(args.buf) then
        require("helpers.mappings").map("Paste Clipboard Image", "i", "<C-v>", paste_clipboard_image, {
          buffer = args.buf,
        })
      end
    end,
  })
end

return M
