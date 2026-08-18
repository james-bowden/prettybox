-- twombly -- the blackboard paintings, 1966-1971.
--
-- Drawn by composition.lua in this folder, which screenframe.lua picks up
-- automatically. One continuous hand runs around the whole frame in ring
-- coordinates, so a line of writing turns the corner instead of stopping at
-- it -- which is most of the reason this body of work fits a window frame.
--
-- THE GROUND IS SLATE, NOT BLACK. Twombly's "blackboards" are not black and
-- they are not boards: they are oil-based house paint, a cool grey rolled and
-- brushed unevenly over canvas, with wax crayon dragged across it. The value
-- below is taken off Untitled (New York City), 1968 -- dark enough that a
-- cream crayon line carries, light enough to read as a painted surface rather
-- than a hole cut in the desktop.
--
-- Keep this in step with GROUND in composition.lua. The composition paints
-- ground-coloured smears back OVER its own writing in order to erase it, and
-- if the two constants drift apart every erasure turns into a visible patch.
--
-- Change `seed` for a different composition in the same hand. The seed also
-- picks one of four tonal schemes -- see SCHEMES in composition.lua.
return {
  fill = { red = 0.204, green = 0.220, blue = 0.231, alpha = 1 },
  seed = 6,
}
