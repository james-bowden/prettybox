--------------------------------------------------------------------
-- prettybox -- example Hammerspoon config
--
-- If you already have an ~/.hammerspoon/init.lua, you do not need this file.
-- The only line that matters is the `require("screenframe")` below; the rest
-- is convenience.
--------------------------------------------------------------------

-- Enables the `hs` command line tool, so you can drive the frame from a
-- shell: `hs -c 'screenframe.status()'`. Optional, but every troubleshooting
-- command in the README assumes it.
require("hs.ipc")

-- The frame itself. Assigning it to a global (rather than a local) is what
-- lets you reach it from `hs -c` and from the Hammerspoon console.
screenframe = require("screenframe")

-- Auto-reload on config edits. Optional, and only worth having while you are
-- editing Lua.
--
-- Two details are load-bearing if you keep it:
--
--  * Coalesced. A burst of writes schedules ONE reload rather than one per
--    file. Theme generators write hundreds of files at a time.
--  * Scoped to exclude frame/. Theme folders carry their own theme.lua and
--    composition.lua, which screenframe watches for itself. Reloading all of
--    Hammerspoon for those is unnecessary, and a running theme generator will
--    otherwise pin a core at ~25%.
local pendingReload = nil
configWatcher = hs.pathwatcher.new(os.getenv("HOME") .. "/.hammerspoon/", function(files)
  for _, file in ipairs(files) do
    if file:sub(-4) == ".lua" and not file:find("/frame/", 1, true) then
      if pendingReload then pendingReload:stop() end
      pendingReload = hs.timer.doAfter(1.5, function()
        hs.console.clearConsole()
        hs.reload()
      end)
      return
    end
  end
end)
configWatcher:start()

hs.alert.show("prettybox loaded", 1)
