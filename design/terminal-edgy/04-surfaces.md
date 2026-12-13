# 04 — Surfaces (Tacit today → Terminal Edgy)

Per-surface translation, keeping layout/behaviour identical. "Toggle" notes
the render-time conditionals beyond token values (everything else follows
from the token layer alone — see 05-toggle-architecture.md).

## Bar (NewBar)

- Strip: flat ground colour (no frost/blur dependency), bottom separator
  hairline only — the material step *is* the depth. No sheen/shadow/wash.
- Left: launcher becomes a glyph button; workspace chips become square
  cells, active cell reverse-video (ink block, ground number); active-window
  title stays mono text, dimmed one step.
- Centre: the notch chip (below) sits in the strip as now.
- Right: icon buttons become glyph buttons; battery becomes block meter +
  number; hover = border brighten, active drawer = reverse wash block.

## Notch / island (IslandContent, IslandHeader)

- Resting chip: square-cornered ruled box; time mono, status glyph from
  the block set; wings unchanged in content.
- Extended sheet: one ruled panel (no coves — square join at screen edge),
  hairline on free sides only (docked edge rule omitted, as DockedRect does).
- Left half: profile panel = ruled box (avatar photo in square frame,
  name/@host/uptime in columns); player panel = ruled box, art rendered
  as half-block art, progress as block meter, transport as glyph buttons.
- Calendar: weekday header UPPERCASE mono (already), today = reverse-video
  block (already the capsule's shape, squared), month nav = `[<]` `[>]`.
- Art flight between wing and card: **removed** (03-motion) — art swaps
  with the sheet.

## Dock (DockContent/DockIconButton)

- Pill becomes a ruled rectangle (radius 0), ground step, hairline border;
  no shadow, no sheen — the system this design replaces them with.
- Icons: monochrome glyphs only (the current monochrome mode becomes the
  only mode); magnification **off** (03-motion), hover = border/inversion.
- Running indicators: dots stay (they are blocks already); focused app =
  reverse-video cell behind its glyph.
- Launch bounce removed; launching state = blinking block cursor on the cell.

## Control centre & bar drawers (SidebarRight, SystemDrawer, VolumePopup)

- Panels: ruled boxes hanging from the bar (square corners, hairline on
  free sides, docked edge rule omitted), no shadow/fade.
- Toggle tiles become `[on]`/`[off]` text switches; sliders become block
  meters with tabular values; section headers UPPERCASE + rule.
- Entrance: one-piece linear slide ≤150 ms from the bar edge, no swell.

## Settings (in-shell SettingsContent)

- Nav rail: ruled panel (already bordered), headings UPPERCASE mono,
  selected row reverse-video (replacing the pill highlight).
- Content pages stay window material per the two-materials rule — in
  Terminal Edgy the *window ground itself* is the terminal ground, so
  panels step from there. The standalone settings app (kit-settings)
  follows when its surfaces are next touched; not part of the first pass.

## Lock, session, picker, notifications

- Lock: ruled clock block panel, mono numerals, square avatar frame.
- Wallpaper picker: tiles become ASCII/block-art previews (density ramp
  in ink+accent) with filename + dimensions in mono meta text; the
  full-screen preview behind the strip stays photographic.
- Notifications: ruled strips, accent tick for action-needed, reverse
  block only for errors.

## Pending / not expressible by tokens alone

- ASCII/half-block rendering of images (needs a small render path —
  new component, see 05 phasing).
- Block meters replacing sliders (component-level variants per control).
- Glyph set replacing Material Symbols (a mapping table, then per-button
  swaps during migration).
