-- kandinsky-minimal -- Gentle Accent, 1934.
--
-- Drawn by composition.lua in this folder, which screenframe.lua picks up
-- automatically. One continuous composition runs around the whole frame in
-- ring coordinates, so long forms cross edges and bend around corners instead
-- of stopping at a tile boundary.
--
-- The ground is PAPER, not slate. The fill below is the same warm off-white
-- used by ../kandinsky/ and ../kandinsky-gentle-accent/ -- a deliberately shared
-- constant, so the three Kandinsky themes sit on one ground rather than three
-- slightly different whites. It is not screen white: it is the lightest
-- passage of Gentle Accent (1934) and of the sheets the works on paper are
-- drawn on.
--
-- composition.lua lays two or three very faint tinted blooms over it -- pink,
-- peach, blue-grey -- because that canvas is mottled rather than flat. It no
-- longer draws haloes: on paper a halo can only grey the sheet down.
--
-- Change `seed` for a completely different composition in the same language.
return {
  fill = { red = 0.988, green = 0.975, blue = 0.932, alpha = 1 },
  seed = 4,
}
