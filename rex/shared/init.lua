-- rex-navigator.nvim
local is_windows = package.config:sub(1, 1) == "\\"
local sep = is_windows and "\\" or "/"

local data
if is_windows then
  local base = os.getenv("LOCALAPPDATA") or (os.getenv("USERPROFILE") .. "\\AppData\\Local")
  data = base .. "\\nvim-data"
else
  data = (os.getenv("XDG_DATA_HOME") or (os.getenv("HOME") .. "/.local/share")) .. "/nvim"
end

-- if using pack
local plugin = table.concat({ data, "site", "pack", "dev", "opt", "rex-navigator.nvim" }, sep)
-- if using lazy.nvim
-- local plugin = table.concat({ data, "lazy", "rex-navigator.nvim" }, sep)

local ok, err = pcall(function()
  dofile(plugin .. "/rex/navigator.lua").setup()
end)
if not ok then
  rex.log("warn", "rex-navigator not loaded: " .. tostring(err))
end

-- markdown-preview
require("plugins.markdown-preview").setup{}
