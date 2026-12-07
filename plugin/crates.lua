-- github.com/saecki/crates.nvim
-- Inline info (latest version, features, vulnerabilities) in Cargo.toml
vim.pack.add({ "https://github.com/saecki/crates.nvim" }, { load = false })

---Cargo.toml's <localleader> keys, for a buffer crates.nvim's language server has attached to.
---@param buf integer
local function map_crate_keys(buf)
  local crates = require("crates")
  -- stylua: ignore
  require("helpers.mappings").buffer_group(buf, { "<localleader>", group = "crates", icon = { icon = "󰆧", color = "orange" } }, {
    { "<localleader>u", crates.update_crate, desc = "Update Crate (semver-compatible)", icon = { icon = "󰳢", color = "green" } },
    { "<localleader>u", crates.update_crates, mode = "x", desc = "Update Crates (semver-compatible)", icon = { icon = "󰳢", color = "green" } },
    { "<localleader>U", crates.upgrade_crate, desc = "Upgrade Crate (latest)", icon = { icon = "󰳡", color = "orange" } },
    { "<localleader>U", crates.upgrade_crates, mode = "x", desc = "Upgrade Crates (latest)", icon = { icon = "󰳡", color = "orange" } },
    { "<localleader>A", crates.upgrade_all_crates, desc = "Upgrade All Crates (latest)", icon = { icon = "󰁟", color = "orange" } },
    { "<localleader>v", crates.show_versions_popup, desc = "Versions", icon = { icon = "󰓹", color = "cyan" } },
    { "<localleader>f", crates.show_features_popup, desc = "Features", icon = { icon = "󰝖", color = "cyan" } },
    { "<localleader>o", crates.open_documentation, desc = "Open docs.rs", icon = { icon = "󰂽", color = "blue" } },
    { "<localleader>r", crates.open_repository, desc = "Open Repository", icon = { icon = "󰳏", color = "blue" } },
  })
end

-- Cargo.toml is the only file that uses this plugin. Trigger on the first
-- BufRead/BufNewFile, then re-fire the event for the triggering buffer so
-- crates.nvim's own just-registered handler attaches to it.
vim.api.nvim_create_autocmd({ "BufRead", "BufNewFile" }, {
  pattern = "Cargo.toml",
  once = true,
  callback = function(ev)
    vim.cmd.packadd("crates.nvim")
    -- Its in-process language server is how completion reaches blink.cmp, and
    -- puts update actions under `gra` and crate details under `gh`.
    require("crates").setup({
      lsp = {
        enabled = true,
        actions = true,
        completion = true,
        hover = true,
        on_attach = function(_, buf)
          map_crate_keys(buf)
        end,
      },
    })
    -- ev.event is BufRead or BufNewFile, both valid vim.api.keyset.events.
    vim.api.nvim_exec_autocmds(ev.event --[[@as vim.api.keyset.events]], { buffer = ev.buf, modeline = false })
  end,
})
