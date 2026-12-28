-- lazy.nvim reads this file before the others here. Omarchy may put its own version back over any file it ships,
-- such as lua/config/options.lua or lazyvim.json, so ours are in lua/user/ and start from here, after Omarchy's.
local lazy = require("lazy.core.config").options
local dir = vim.fn.stdpath("config") .. "/lua/user/"

lazy.lockfile = dir .. "lazy-lock.json"
-- lazy's backdrop would pick up 'winborder' and frame the whole screen
lazy.ui.border, lazy.ui.backdrop = "rounded", 100

-- A new machine does not have LazyVim yet. lazy.nvim installs it and reads this file again.
if not LazyVim then
  return {}
end

local function load(name)
  LazyVim.try(function()
    require("user." .. name)
  end, { msg = "Failed loading user." .. name })
end

load("options") -- before the extras, since some of them read a vim.g switch while they load
local group = vim.api.nvim_create_augroup("user_config", { clear = true })
for event, name in pairs({ LazyVimKeymaps = "keymaps", LazyVimAutocmds = "autocmds" }) do
  vim.api.nvim_create_autocmd("User", {
    group = group,
    pattern = event,
    callback = function()
      load(name)
    end,
  })
end

-- LazyVim has already imported the extras that Omarchy lists. Its own import list, read again with our file, adds
-- ours, and :LazyExtras writes there too. They still come before every other file of this folder; LazyVim's check
-- would complain because it only looks at the name of the folder.
LazyVim.config.json.path = dir .. "lazyvim.json"
LazyVim.config.json.load()
vim.g.lazyvim_check_order = false
return { import = "lazyvim.plugins.xtras" }
