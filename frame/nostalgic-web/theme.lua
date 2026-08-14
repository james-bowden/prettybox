-- nostalgic-web -- Web 1.0 / GeoCities era.
--
-- Starfield wallpaper, ordered-dithered 256-colour gradients, rainbow <hr>
-- rules, "under construction" tape, Windows 95 chrome, hit counters, 88x31
-- badges and a light CRT/VHS pass, all drawn from the 216-colour web-safe
-- cube.
--
-- Tiles come from generate.py in this folder; re-run it with a different
-- --seed to reshuffle the whole set. Edge images are auto-discovered
-- (top-1.png ... top-21.png) and cycled, so each edge is built from many
-- distinct panels rather than one repeat.
return {
  -- #000033, the ground nearly every tile is painted on, so the sliver left
  -- by the rounded inner corners blends instead of showing a seam.
  fill = { red = 0.0, green = 0.0, blue = 0.2, alpha = 1 },

  edges = {
    top    = { mode = "tile" },
    bottom = { mode = "tile" },
    left   = { mode = "tile" },
    right  = { mode = "tile" },
  },
}
