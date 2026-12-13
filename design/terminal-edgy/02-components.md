# 02 — Components

Every component is text and/or blocks inside a rule. If it needs an icon
font or a picture to make sense, it is wrong for this system.

## Buttons & actions

- Default: bracketed label `[ LABEL ]`, ground fill, ink text, 1 px border
  on the ground step.
- Hover: border brightens to `ink_secondary`; label does not move or grow.
- Pressed/active: reverse video (accent or ink block, ground text).
  This is the *only* place accent fills appear besides status.
- Icon-only buttons become glyph buttons from the block/ASCII set
  (`[+ ]`, `[− ]`, `[×]`, `▸`, `●`) with the shared tooltip as plain text.
  Material Symbols are not used in this system.

## Lists & rows

- Cursor marker `>` in a fixed gutter column; the selected row is
  reverse-video across its full width (not a pill, not a wash).
- Row meta text (time, size, state) right-aligns in its own dim column.
- Group headers: UPPERCASE tracked label + rule underneath.

## Toggles, sliders, progress

- Toggle: `[on]` / `[off]` text switch, `on` in accent.
- Slider/progress: block meter, 10–20 cells, `█` filled / `░` empty,
  value as tabular number after the meter. Dragging snaps to cells.
- Volume/battery icons become meter + number; no pictograms.

## Cards & panels

- A panel is a ruled box: 1 px border, square corners, header row
  (UPPERCASE title left, meta right) over a rule, body below.
  Nested panels (a card in a panel) step the ground up one level and keep
  their own border — depth by steps (01-foundations), never shadow.
- Corner ticks (`┌ ┐ └ ┘` feel) are implied by the border itself; do not
  draw literal corner glyphs except in ASCII-art imagery.

## Imagery (media art, thumbnails, wallpaper preview)

- Small images (album art, picker tiles, previews) render as
  half-block/density art (Chafa-style `▀▄` / `░▒▓█`) in ink + accent,
  at cell resolution fitted to the component — a *mode* for imagery,
  not a replacement for full-colour art at large sizes.
- Large imagery (the wallpaper itself, lock screen) stays photographic;
  the system frames it with rules/blocks, it does not redraw it.
- Avatar/profile pictures stay photographic inside a square ruled frame.

## Feedback

- Toasts/peeks: one text line in a ruled strip, accent left border tick
  (`▸`) or reverse block for errors. No pill, no shadow.
- Tooltips: plain single line above a rule-less ground step; appear
  instantly after the first in a sweep (no per-tooltip ceremony).
