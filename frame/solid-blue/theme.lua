-- Flat blue border, no images.
--
-- Any file named top.png / left.png / corner-tl.png etc. dropped into this
-- folder is picked up automatically; with none present you just get `fill`.
-- Useful as a sanity check: if something looks wrong, switching here shows
-- whether the geometry or the theme is at fault.
return {
  -- Kept out of the main menu list. Not deprecated -- just not something
  -- reached for often, so it sits below the separator without an "(old)" tag.
  secondary = true,

  fill = { red = 0.10, green = 0.45, blue = 0.95, alpha = 1 },
}
