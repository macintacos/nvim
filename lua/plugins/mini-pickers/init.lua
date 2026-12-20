---Customised entries for `MiniPick.registry`.
---
---Each submodule is required on first use rather than at startup, so opening
---`:Pick files` never loads the LSP or git picker code.

local M = {}

---Register the customised pickers. Must run after `mini.pick` and `mini.extra`
---have been set up, since it writes into the registry they create.
function M.setup()
  require("plugins.mini-pickers.keys").install()
  require("plugins.mini-pickers.preview").setup()

  MiniPick.registry.files = function()
    return require("plugins.mini-pickers.files").pick()
  end

  MiniPick.registry.buffers = function(local_opts)
    return MiniPick.builtin.buffers(local_opts, {
      source = { show = require("plugins.mini-pickers.render").show_paths },
      window = require("plugins.mini-pickers.preview").window(),
    })
  end

  MiniPick.registry.oldfiles = function(local_opts)
    return MiniExtra.pickers.oldfiles(local_opts, {
      source = { show = require("plugins.mini-pickers.render").show_paths },
    })
  end

  MiniPick.registry.grep_live = function(local_opts)
    return require("plugins.mini-pickers.grep").pick(local_opts)
  end

  MiniPick.registry.lsp = function(local_opts, opts)
    local_opts = local_opts or {}
    local scope = tostring(local_opts.scope or "")
    if scope == "document_symbol" then
      return require("plugins.mini-pickers.outline").pick(local_opts)
    end
    -- mini.extra sends `workspace/symbol` with an empty query unless given one.
    -- emmylua_ls answers that with every symbol, but other servers may answer
    -- nothing, so an unseeded workspace picker can open empty. The word under
    -- the cursor is the seed.
    if scope == "workspace_symbol" and local_opts.symbol_query == nil then
      local_opts.symbol_query = vim.fn.expand("<cword>")
    end
    if not scope:find("symbol") then
      return require("plugins.mini-pickers.locations").pick(local_opts, opts)
    end
    return require("plugins.mini-pickers.workspace").pick(local_opts, scope)
  end

  MiniPick.registry.git_blame_line = function()
    return require("plugins.mini-pickers.git").blame_line()
  end

  MiniPick.registry.which_key = function()
    return require("plugins.mini-pickers.whichkey").pick()
  end

  MiniPick.registry.tabs = function()
    return require("plugins.mini-pickers.tabs").pick()
  end
end

return M
