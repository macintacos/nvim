-- github.com/mrcjkb/rustaceanvim
-- rust-analyzer wrapper with extra Rust UX (lazy-loaded on FileType rust)
vim.pack.add({ "https://github.com/mrcjkb/rustaceanvim" }, { load = false })

local Cmd = require("helpers.mappings").Cmd

-- :RustLsp ssr's own prompt reads vim.ui.input's answer synchronously, which mini.input never gives.
local function structural_replace()
  vim.ui.input({ prompt = "SSR (pattern ==>> template): " }, function(query)
    if query and query ~= "" then
      vim.cmd.RustLsp({ "ssr", query })
    end
  end)
end

---Rust's <localleader> keys, for a buffer rust-analyzer has attached to.
---@param buf integer
local function map_rust_keys(buf)
  -- stylua: ignore
  require("helpers.mappings").buffer_group(buf, { "<localleader>", group = "rust", icon = { cat = "filetype", name = "rust" } }, {
    { "<localleader>a", Cmd("RustLsp codeAction"), desc = "Code Actions (Grouped)", icon = { icon = "󰛨", color = "yellow" } },
    { "<localleader>h", Cmd("RustLsp hover actions"), desc = "Hover Actions", icon = { icon = "󰋽", color = "cyan" } },
    { "<localleader>d", Cmd("RustLsp renderDiagnostic current"), desc = "Full Diagnostic (as cargo shows it)", icon = { icon = "󰗖", color = "red" } },
    { "<localleader>e", Cmd("RustLsp explainError current"), desc = "Explain Error Code", icon = { icon = "󰘥", color = "purple" } },
    { "<localleader>l", Cmd("RustLsp relatedDiagnostics"), desc = "Related Diagnostics", icon = { icon = "󰌹", color = "red" } },
    { "<localleader>r", Cmd("RustLsp runnables"), desc = "Run Target", icon = { icon = "󰐊", color = "green" } },
    { "<localleader>R", Cmd("RustLsp! runnables"), desc = "Rerun Last Target", icon = { icon = "󰑙", color = "green" } },
    { "<localleader>t", Cmd("RustLsp testables"), desc = "Run Test", icon = { icon = "󰙨", color = "green" } },
    { "<localleader>T", Cmd("RustLsp! testables"), desc = "Rerun Last Test", icon = { icon = "󰑙", color = "green" } },
    { "<localleader>D", Cmd("RustLsp debuggables"), desc = "Debug Target", icon = { icon = "󰃤", color = "red" } },
    { "<localleader>m", Cmd("RustLsp expandMacro"), desc = "Expand Macro", icon = { icon = "󰁌", color = "cyan" } },
    { "<localleader>o", Cmd("RustLsp openDocs"), desc = "Open docs.rs", icon = { icon = "󰂽", color = "blue" } },
    { "<localleader>p", Cmd("RustLsp parentModule"), desc = "Parent Module", icon = { icon = "󱏒", color = "cyan" } },
    { "<localleader>C", Cmd("RustLsp openCargo"), desc = "Open Cargo.toml", icon = { cat = "file", name = "Cargo.toml" } },
    { "<localleader>s", structural_replace, desc = "Structural Search & Replace", icon = { icon = "󰛔", color = "blue" } },
  })
end

-- rust-analyzer is the toolchain's own rustup component, which mise installs,
-- not Mason's build, which targets a different toolchain than the project's.
--
-- rustaceanvim is configured via the global vim.g.rustaceanvim, which it
-- reads when its ftplugin first runs. Set this BEFORE the packadd below.
vim.g.rustaceanvim = {
  server = {
    on_attach = function(_, buf)
      map_rust_keys(buf)
    end,
    default_settings = {
      ["rust-analyzer"] = {
        -- Builds into target/rust-analyzer, so its checks never wait on a terminal
        -- cargo's lock on target/.
        cargo = { targetDir = true },
        check = { command = "clippy" },
      },
    },
  },
}

-- rustaceanvim ships an ftplugin that wires up rust-analyzer the moment
-- it loads, so packadd it the first time a Rust buffer appears, then
-- re-fire FileType so the just-loaded ftplugin runs against this buffer.
-- nvim-dap loads first: rustaceanvim offers the Debug code lens, and loads
-- rust-analyzer's debug targets into nvim-dap, only if it finds nvim-dap loaded.
vim.api.nvim_create_autocmd("FileType", {
  pattern = "rust",
  once = true,
  callback = function()
    require("helpers.dap").load()
    vim.cmd.packadd("rustaceanvim")
    vim.api.nvim_exec_autocmds("FileType", { pattern = "rust" })
  end,
})
