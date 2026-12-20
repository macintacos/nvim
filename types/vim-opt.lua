---@meta
-- Neovim 0.13 types these accessors as table<string, vim.Option>, which makes the
-- plain values they also take (`vim.opt.wrap = true`) type errors. 0.12 left them
-- untyped, as here.

---@type table<string, any>
vim.opt = {}
---@type table<string, any>
vim.opt_local = {}
---@type table<string, any>
vim.opt_global = {}
