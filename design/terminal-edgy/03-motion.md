# 03 — Motion

Terminal motion is mechanical: things step, snap or are typed. Nothing
springs, overshoots, scales or fades through blur.

## Rules

- **No springs, no bezier overshoot, no scale.** State changes are either
  instant or a short stepped transition (90 ms draft token) with a linear
  or step-eased curve.
- Panels/drawers slide or appear in one piece along their docked edge
  (spatial continuity is kept — they still come *from* their edge/button —
  but linearly, no swell, no bounce).
- Hover/press feedback is colour/border/inversion only, instant or ≤90 ms.
  Nothing grows toward the pointer (no magnification, no lift).
- The one organic element allowed: a blinking cursor block (`blink_ms`
  token) on at most one element at a time (the active input/cursor row),
  and only where a real text cursor exists.
- Rare, deliberate moments (first run, a completed job) may *type* their
  reveal character by character. This is the only stagger permitted, and
  it must never block input — interaction is live from frame one.
- Reduced motion: everything becomes instant (no steps, no blink).
  This system is already near that floor; respect it anyway.

## What dies from the Tacit system

Expressive spatial springs (notch morph, drawer spring+swell), magnification
(dock), launch bounce, art flight between surfaces, crossfades with blur.
Each becomes: instant swap, one-piece slide ≤150 ms, or a typed reveal
where the moment earns it.
