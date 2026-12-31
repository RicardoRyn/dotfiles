require("hs.ipc")
require("modules.copy_bundle_id")
require("modules.zen_tabs")
require("modules.rrefine")
-- require("modules.glass_launcher")

-- reload the notification
local key = "ReloadWatcher"
local pid = hs.application.get(hs.processInfo.bundleID):pid()
if hs.settings.get(key) == pid then
    hs.notify.new({ title = "Hammerspoon", informativeText = "Configuration reloaded" }):send()
end
hs.settings.set(key, pid)
