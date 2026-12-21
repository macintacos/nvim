---A mini.pick picker with two modes, as Neovim edits text: insert mode types the
---query, and normal mode moves through the matches and runs the picker's keys.
---
---mini.pick has one set of mappings per picker, so normal mode maps every
---printable key, each to its action or to nothing, and insert mode unmaps them
---again, so they type.

local preview = require("plugins.mini-pickers.preview")
local view = require("plugins.wrk-refs.view")

local M = {}

-- Normal mode's prompt prefix takes normal mode's purple through the list window's 'winhighlight'.
local NORMAL_PREFIX = "MiniPickPromptPrefix:MiniPickPromptPrefixNormal"

local MOVES = { j = "<C-n>", k = "<C-p>" }

---@class wrk-refs.Action
---@field key string The key in normal mode, as a mapping writes it, such as `t` or `<CR>`.
---@field label string The keybar's word for it.
---@field run fun(item: any): boolean? Runs on the current item; true closes the picker.

---@class wrk-refs.ModalOpts
---@field source table mini.pick's `source`; it needs a `show`.
---@field actions wrk-refs.Action[] Normal mode's keys, in keybar order.
---@field mode? "insert"|"normal" The mode it opens in; insert by default.
---@field query? string[] The query it opens on.
---@field current? integer The index in `source.items` of the item it opens on.

---Add or remove normal mode's prompt prefix in `win`'s 'winhighlight'.
---@param win integer
---@param normal boolean
local function prefix_hl(win, normal)
  local hl = vim.wo[win].winhighlight:gsub(",?" .. vim.pesc(NORMAL_PREFIX), "")
  if normal then
    hl = hl == "" and NORMAL_PREFIX or hl .. "," .. NORMAL_PREFIX
  end
  vim.wo[win].winhighlight = hl
end

---The keybar's keys in `mode`.
---@param mode "insert"|"normal"
---@param actions wrk-refs.Action[]
---@return wrk-refs.KeyLabel[]
local function keybar(mode, actions)
  if mode == "insert" then
    return { { key = "↵", label = "normal mode" } }
  end
  local keys = vim.tbl_map(function(a)
    return { key = a.key == "<CR>" and "↵" or a.key, label = a.label }
  end, actions)
  return vim.list_extend(keys, { { key = "J/K", label = "scroll" }, { key = "i", label = "search" } })
end

---Open the picker, with a side preview whose keybar follows the mode. Returns once it closes.
---@param opts wrk-refs.ModalOpts
function M.start(opts)
  local mode = "insert" ---@type "insert"|"normal"
  local caret ---@type string?
  local actions = {}
  for _, action in ipairs(opts.actions) do
    actions[action.key] = action
  end

  ---@param key string
  ---@return boolean?
  local function run(key)
    local item = (MiniPick.get_picker_matches() or {}).current
    if item ~= nil and actions[key] then
      return actions[key].run(item)
    end
  end

  ---@type fun(next: "insert"|"normal")
  local set_mode

  ---@param char string
  ---@return boolean?
  local function on_normal(char)
    if MOVES[char] then
      vim.api.nvim_feedkeys(vim.keycode(MOVES[char]), "it", false)
    elseif char == "J" or char == "K" then
      preview.scroll(char == "J" and 1 or -1)
    elseif char == "i" then
      set_mode("insert")
    elseif char == "q" then
      return true
    else
      return run(char)
    end
  end

  set_mode = function(next)
    mode = next
    caret = caret or assert(MiniPick.get_picker_opts()).window.prompt_caret
    local mappings = {}
    for byte = 32, 126 do
      local char = string.char(byte)
      mappings["normal_" .. byte] = {
        char = mode == "normal" and char or "",
        func = function()
          return on_normal(char)
        end,
      }
    end
    MiniPick.set_picker_opts({ mappings = mappings, window = { prompt_caret = mode == "insert" and caret or "" } })
    prefix_hl(assert(MiniPick.get_picker_state()).windows.main, mode == "normal")
    preview.refit()
    vim.cmd.redraw()
  end

  -- Restores the query, item, and mode it opens on, once the picker is up.
  -- Fires on the next MiniPickStart, which may not be this picker's: MiniPick.start
  -- returns early from the command-line window, leaving the hook armed.
  vim.api.nvim_create_autocmd("User", {
    group = vim.api.nvim_create_augroup("WrkRefs.Start", { clear = true }),
    pattern = "MiniPickStart",
    once = true,
    callback = function()
      local started = MiniPick.get_picker_opts()
      if not (started and started.source.show == opts.source.show) then
        return
      end
      if opts.query and #opts.query > 0 then
        MiniPick.set_picker_query(opts.query)
      end
      if opts.current then
        MiniPick.set_picker_match_inds({ opts.current }, "current")
      end
      if opts.mode == "normal" then
        set_mode("normal")
      end
    end,
  })

  MiniPick.start({
    source = opts.source,
    mappings = {
      -- Enter switches modes, so mini.pick's own choosing keys go.
      choose = "",
      choose_in_split = "",
      choose_in_tabpage = "",
      choose_in_vsplit = "",
      choose_marked = "",
      enter = {
        char = "<CR>",
        func = function()
          if mode == "insert" then
            set_mode("normal")
            return
          end
          return run("<CR>")
        end,
      },
    },
    window = preview.window({
      footer = function(width)
        return view.keybar(keybar(mode, opts.actions), width)
      end,
    }),
  })
end

return M
