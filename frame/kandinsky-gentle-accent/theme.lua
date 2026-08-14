-- kandinsky-gentle-accent -- after GENTLE ACCENT (1934): signs written along
-- staves, on paper.
--
-- Named for the painting rather than for the machinery. It began as an
-- animated theme, hence the `motion` block below and the folder's timer
-- plumbing; motion is off and the frame is still. The drift is still
-- implemented and one setting away, but it is no longer what this is.
--
-- Drawn by composition.lua in this folder. The ground is paper: a slightly
-- warm near-white rather than a clinical 1.0 white, softly mottled with faint
-- pink, peach and blue-grey blooms, as the canvas is. The palette is chalky
-- -- there is no saturated primary anywhere in this painting -- and black
-- appears only as a hairline, never as a mass.
--
-- The `fill` below is a SHARED CONSTANT across all three Kandinsky themes,
-- not an arbitrary pick -- copy it, do not re-choose it. See NOTES.md.
--
-- Change `seed` for a completely different composition in the same language.
--
-- THE OFF SWITCH, three ways, in increasing order of finality:
--   hs -c 'kandinskyMotionStop()'    freeze now (only exists while animating)
--   mode = "off" below                still composition, no timer ever created
--   the menu bar's "Turn frame OFF"   stops the timer on the next tick
--
--------------------------------------------------------------------
-- THE ONE NUMBER THAT MATTERS -- WHEN A TIMER IS RUNNING
--
--     CPU %  =  fps x (2.05 + 0.652 x TOTAL ELEMENTS) / 10
--
-- Measured with probe.lua against a running Hammerspoon. Any change at all
-- redraws the WHOLE canvas, so a static element costs exactly as much as a
-- moving one, and writing one attribute costs the same as writing eighty-five.
-- Canvas area is irrelevant; so is wantsLayer.
--
-- READ THE `fps` IN THAT FORMULA. It is a PER-FRAME cost, and with mode="off"
-- there are no frames: no hs.timer is created, the canvas is drawn once when
-- the frame is built, and the element count stops being a budget at all. The
-- sibling `kandinsky` theme draws ~350 elements for 0.3% of a core.
--
-- So composition.lua carries two budgets and picks by mode:
--
--       mode = "off"                 ~140 elements   (SHIPPING)
--       mode = "physics" / "drift"     18 elements
--
-- Measured on THIS composition, animated, on its own canvas, at 22 elements:
--
--       2fps ->  4.6%      5fps -> 11.0%
--       3fps ->  7.2%     10fps -> 20.3%
--
-- which is why, when it did animate, it ran at 2fps and at 18 elements rather
-- than 22 -- about 3.8%, or 0.19% of a core per element, forever, moving or
-- not. That is what motion cost, and it is what motion was turned off to stop
-- paying. Switching mode back restores the 18-element budget automatically;
-- there is no number here to edit by hand.
--------------------------------------------------------------------
--   mode     "physics" drift + soft collisions + clustering + contact rings
--            "drift"   drift only; signs pass through each other
--            "off"     a still composition; no hs.timer is created at all
--   fps      Timer rate, capped at 30. This IS the CPU budget -- cost is
--            exactly linear in it, measured.
--   stagger  Each sign is updated every Nth frame. This buys NOTHING on CPU
--            -- the canvas redraws in full whenever anything changes -- and
--            costs smoothness, so it defaults to 1. Kept only as a knob.
--   speed    Multiplies every velocity, rotation and pulse rate.
--   attract  Weak mid-range pull that lets clusters form. 0 leaves plain
--            collisions. Above about 2 the whole population collapses into
--            one permanent clump -- see NOTES.md.
--   rotate   Slow rotation, applied only to forms that have no up: circles,
--            dots, kidneys. A dome standing on stems keeps the band's own
--            orientation, which already turns with the corners.
--   pulse    Signs breathe, a few percent, over 11 to 28 seconds.
--   density  Scales how many clusters are placed.
--   spark    A fine circle is born where two signs touch, expands and fades.
--            OFF: it needs ~10fps to read as a gesture rather than a glitch,
--            and costs three elements -- an eighth of the budget -- for
--            something visible 4% of the time. Physics mode only.
--------------------------------------------------------------------

-- MOTION IS OFF. 2fps for ~3.8% of a core bought drift you could barely
-- perceive -- by design, it sat below the threshold where peripheral vision
-- notices stepping -- which is 3.8% of a core for something you are not
-- supposed to be able to see. A still frame is one draw.
--
-- With no timer the cost model above stops applying, so the composition is
-- built out to fill the paper properly: registers on all four edges, one to
-- two pieces of ornament on each, and about twenty distinct signs in
-- circulation. Set mode back to "physics" or "drift" and composition.lua
-- picks the 18-element budget again on its own. Nothing to edit by hand.
local motion = {
  mode    = "off",
  fps     = 2,
  stagger = 1,
  speed   = 1.0,
  attract = 0.6,
  rotate  = true,
  pulse   = true,
  density = 1.0,
  spark   = false,
}

-- Fallback for the offline tools (sweep.py, render.py, probe.lua), which have
-- no engine to hand them ctx.motion. composition.lua prefers ctx.motion.
KANDINSKY_MOTION = motion

return {
  fill = { red = 0.988, green = 0.975, blue = 0.932, alpha = 1 },
  seed = 9,
  motion = motion,
}
