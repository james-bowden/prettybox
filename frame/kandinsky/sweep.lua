local OUT = os.getenv("HOME") .. "/.hammerspoon/_sweep.out"
hs.timer.doAfter(0, function()
  local ok, err = pcall(function()
    local f = loadfile(os.getenv("HOME").."/.hammerspoon/frame/kandinsky/composition.lua")()
    local L,T,R,B,RAD = 60,85,1860,1020,10
    local function depth(x,y)
      if x<=L or x>=R or y<=T or y>=B then return 0 end
      local d = math.min(x-L, R-x, y-T, B-y)
      local ccx, ccy
      if x < L+RAD then ccx = L+RAD elseif x > R-RAD then ccx = R-RAD end
      if y < T+RAD then ccy = T+RAD elseif y > B-RAD then ccy = B-RAD end
      if ccx and ccy then
        local dist = math.sqrt((x-ccx)^2 + (y-ccy)^2)
        if dist > RAD then return 0 end
        return math.min(d, RAD - dist)
      end
      return d
    end
    local function worstFor(seed)
      local els = f({W=1920,H=1055,ix=60,iy=60,iw=1800,ih=935,ox=0,oy=25,seed=seed,time=0})
      local w = 0
      for _,e in ipairs(els) do
        local sw = (e.strokeWidth or 0)/2
        if e.type=="circle" then
          local cx,cy = e.center.x, e.center.y
          local nx = math.max(L, math.min(cx, R))
          local ny = math.max(T, math.min(cy, B))
          local pen = (e.radius+sw) - math.sqrt((cx-nx)^2 + (cy-ny)^2)
          if depth(cx,cy) > 0 then pen = e.radius+sw+depth(cx,cy) end
          if pen > w then w = pen end
        elseif e.type=="segments" then
          for _,p in ipairs(e.coordinates) do
            local d = depth(p.x,p.y)
            if d > 0 and d+sw > w then w = d+sw end
          end
        end
      end
      return w
    end
    local worst, bad = 0, 0
    for seed = 1, 60 do
      local w = worstFor(seed)
      if w > worst then worst, bad = w, seed end
    end
    local fh = io.open(OUT, "w")
    fh:write(string.format("seeds 1-60: worst=%.2fpt (seed %d)\n", worst, bad))
    fh:close()
  end)
  if not ok then
    local fh = io.open(OUT, "w"); fh:write("ERROR: "..tostring(err).."\n"); fh:close()
  end
end)
return "sweep started"
