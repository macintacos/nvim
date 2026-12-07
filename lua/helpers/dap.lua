local M = {}

-- Every kind of breakpoint shares one red group and differs by glyph;
-- lua/config/highlights.lua colors the groups.
local SIGNS = {
  DapBreakpoint = { text = "", texthl = "DapBreakpoint" },
  DapBreakpointCondition = { text = "", texthl = "DapBreakpoint" },
  DapLogPoint = { text = "", texthl = "DapBreakpoint" },
  DapBreakpointRejected = { text = "", texthl = "DapBreakpointRejected" },
  DapStopped = { text = "", texthl = "DapStopped", linehl = "DapStoppedLine" },
}

---nvim-dap, loading it and nvim-dap-view on the first call.
---@return table dap
function M.load()
  if not package.loaded.dap then
    -- nvim-dap defines its letter signs on load unless these exist first.
    for name, sign in pairs(SIGNS) do
      vim.fn.sign_define(name, sign)
    end
    vim.cmd.packadd("nvim-dap")
    vim.cmd.packadd("nvim-dap-view")
    -- dapview.Config makes every field required, but setup() deep-merges a subset onto its defaults.
    ---@diagnostic disable-next-line: missing-fields, param-type-mismatch
    require("dap-view").setup({ auto_toggle = true })
  end
  return require("dap")
end

---nvim-dap-view, loading nvim-dap first.
---@return table dap_view
function M.view()
  M.load()
  return require("dap-view")
end

return M
