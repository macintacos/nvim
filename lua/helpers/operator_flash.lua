---Yank and paste feedback: the region flashes solid, then fades out as a tint of the
---flash's hue, with the code's own colors showing through.
local M = {}

local SOLID_MS = 100
local STEP_MS = 40
-- Shares of the flash's hue mixed into the editor background. At 20%, every syntax
-- color holds at least 3.4:1, over the brief's 3:1 floor, on the green and purple flashes in both themes.
local FADE = { 0.2, 0.11, 0.05 }

---@type table<string, uv.uv_timer_t>
local timers = {}

---The highlights the fade after a flash steps through: tints of the flash's
---background over the editor's, with no foreground so syntax colors show. Empty when
---either has no background.
---@param flash_bg integer?
---@param editor_bg integer?
---@return vim.api.keyset.highlight[]
function M._fade(flash_bg, editor_bg)
  if not (flash_bg and editor_bg) then
    return {}
  end

  local blend = require("helpers.palette").blend
  local from, to = ("#%06x"):format(editor_bg), ("#%06x"):format(flash_bg)
  return vim.tbl_map(function(share)
    return { bg = blend(from, to, share) }
  end, FADE)
end

---Define `<group>Fade1..n`, the steps a flash of `group` fades through, from its
---current colors and Normal's. Call it again whenever either changes.
---@param group string The highlight group with the flash's colors.
function M.set_fade_hl(group)
  local function bg(name)
    return vim.api.nvim_get_hl(0, { name = name, link = false }).bg
  end
  local fade = M._fade(bg(group), bg("Normal"))
  for step = 1, #FADE do
    vim.api.nvim_set_hl(0, group .. "Fade" .. step, fade[step] or {})
  end
end

---Flash the text the current TextYankPost or TextPutPost event touched.
---@param group string The highlight group with the flash's colors.
function M.region(group)
  if vim.fn.reg_executing() ~= "" then
    return
  end
  local frame_group = group .. "Frame"

  vim.api.nvim_set_hl(0, frame_group, { link = group })
  vim.hl.hl_op({ higroup = frame_group, timeout = SOLID_MS + STEP_MS * #FADE })

  local timer = timers[group] or assert(vim.uv.new_timer())
  timers[group] = timer
  local step = 0
  timer:start(
    SOLID_MS,
    STEP_MS,
    vim.schedule_wrap(function()
      step = step + 1
      if step <= #FADE then
        vim.api.nvim_set_hl(0, frame_group, { link = group .. "Fade" .. step })
      else
        timer:stop()
      end
    end)
  )
end

return M
