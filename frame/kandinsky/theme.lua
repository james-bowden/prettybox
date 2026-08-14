-- Kandinsky, Bauhaus period -- procedural.
--
-- Drawn by composition.lua in this folder, which is picked up automatically.
-- One continuous composition runs around the whole frame in ring coordinates,
-- so long forms cross edges and bend around corners instead of stopping at a
-- tile boundary. Nothing here is pre-rendered, so it rescales with the
-- AeroSpace gap and is ready to be animated.
--
-- Change `seed` for a completely different composition in the same language.
return {
  -- Warm paper ground, shared verbatim across all three Kandinsky themes --
  -- a deliberate constant, not an arbitrary pick, so they sit on one ground.
  -- Reads as aged paper rather than screen white: the lightest passage of
  -- Gentle Accent (1934) and of the sheets the works on paper are drawn on.
  -- Blue is the channel doing the work; lower it for more yellow, raise it
  -- toward the other two for a cooler, whiter sheet.
  fill = { red = 0.988, green = 0.975, blue = 0.932, alpha = 1 },
  seed = 7,
}
