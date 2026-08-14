--------------------------------------------------------------------
-- aerogaps.lua
-- Reads outer gap values out of ~/.aerospace.toml so the drawn frame
-- always matches the real tiling gaps. Single source of truth: you edit
-- aerospace.toml, and the frame follows.
--
-- Handles both AeroSpace gap forms:
--   constant     outer.top = 60
--   per monitor  outer.top = [{ monitor.main = 16 }, { monitor."foo" = 32 }, 24]
--------------------------------------------------------------------

local M = {}

-- AeroSpace searches these in order; so do we. Reading only ~/.aerospace.toml
-- silently produced fallback gaps for anyone using the XDG location.
M.paths = {
  (os.getenv("XDG_CONFIG_HOME") or (os.getenv("HOME") .. "/.config"))
    .. "/aerospace/aerospace.toml",
  os.getenv("HOME") .. "/.config/aerospace/aerospace.toml",
  os.getenv("HOME") .. "/.aerospace.toml",
}

-- The first config that exists, or nil. Also what the file watcher should
-- watch, so gap edits still apply live wherever the config lives.
function M.configPath()
  for _, path in ipairs(M.paths) do
    local fh = io.open(path, "r")
    if fh then fh:close() return path end
  end
  return nil
end
M.fallback = 60 -- used only if the file or a key can't be read

local SIDES = { "top", "bottom", "left", "right" }

-- Does an AeroSpace monitor pattern match this screen?
-- AeroSpace patterns are case-insensitive regexes plus the keywords
-- main / secondary / built-in. Lua has no regex, so names fall back to a
-- case-insensitive substring test, which is what real monitor names need.
local function monitorMatches(pattern, screen, isMain)
  pattern = pattern:lower()
  if pattern == "main" then return isMain end
  if pattern == "secondary" then return not isMain end

  local name = (screen:name() or ""):lower()
  if pattern == "built-in" or pattern == "built%-in" then
    return name:find("built", 1, true) ~= nil
  end
  return name:find(pattern, 1, true) ~= nil
end

-- Evaluate one right-hand side value for a given screen.
local function evalValue(rhs, screen, isMain)
  rhs = rhs:match("^%s*(.-)%s*$")

  local constant = tonumber(rhs)
  if constant then return constant end

  if rhs:sub(1, 1) ~= "[" then return nil end

  -- Ordered list of { monitor.PATTERN = N } entries; first match wins.
  for block in rhs:gmatch("%b{}") do
    local pattern, value = block:match("monitor%s*%.%s*(.-)%s*=%s*(%-?%d+)")
    if pattern and value then
      pattern = pattern:gsub('^"(.*)"$', "%1"):gsub("^'(.*)'$", "%1")
      if monitorMatches(pattern, screen, isMain) then
        return tonumber(value)
      end
    end
  end

  -- No pattern matched: the trailing bare number is the default.
  return tonumber(rhs:match(",%s*(%-?%d+)%s*%]%s*$"))
end

-- Pull the raw `outer.<side>` strings out of the [gaps] table.
local function readGapsSection()
  local path = M.configPath()
  if not path then return nil, nil end
  local fh = io.open(path, "r")
  if not fh then return nil, nil end

  -- Both spellings are valid TOML and both appear in the wild:
  --   [gaps]        outer.top = 60
  --   [gaps.outer]  top = 60
  local raw, section = {}, nil
  for line in fh:lines() do
    local header = line:match("^%s*%[([^%]]+)%]")
    if header then
      section = (header == "gaps" and "gaps")
             or (header == "gaps.outer" and "outer")
             or nil
    elseif section then
      local key, value
      if section == "outer" then
        key, value = line:match("^%s*(%a+)%s*=%s*(.+)$")
      else
        key, value = line:match("^%s*outer%s*%.%s*(%a+)%s*=%s*(.+)$")
      end
      if key then
        -- Strip trailing comments, but not a # inside a quoted monitor name.
        if not value:find('"') and not value:find("'") then
          value = value:gsub("%s*#.*$", "")
        end
        raw[key] = value
      end
    end
  end
  fh:close()
  return raw, path
end

-- Returns { top =, bottom =, left =, right = } in points for one screen.
-- `source` is the config that supplied the numbers, or nil if none did and
-- every side fell back. status() surfaces that, so "the frame covers my
-- windows" is diagnosable instead of looking like authoritative numbers.
function M.forScreen(screen)
  local raw, path = readGapsSection()
  raw = raw or {}
  local isMain = (screen:id() == hs.screen.mainScreen():id())

  local out, parsed = { source = path }, 0
  for _, side in ipairs(SIDES) do
    local value = raw[side] and evalValue(raw[side], screen, isMain) or nil
    if value then parsed = parsed + 1 end
    out[side] = value or M.fallback
  end
  if parsed == 0 then out.source = nil end
  return out
end

return M
