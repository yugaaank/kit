# 01 — Foundations

Thesis: **the shell is a TTY output device.** Everything is text, rules and
blocks on a near-black ground. Prestige comes from discipline (alignment,
contrast steps, reverse video), never from blur, shadow, sheen or rounding —
the effects the Tacit system uses for depth are replaced, not restyled.

## Colour

- Ground is near-black (`#0B0C16` Hackerman-grade). Raised surfaces step up
  in luminance only (`ground_raised`), never in hue.
- Ink ladder by luminance (maps 1:1 onto Tacit ink roles):
  `ink` (primary text) → `ink_secondary` → `ink_faint` (meta/disabled).
  Hierarchy is luminance steps, not colour.
- **One accent** (phosphor green in the draft tokens). Semantic ANSI colours
  mean exactly one thing each: green = ok/live, yellow = warn, red = error,
  cyan = info. Accent/semantic colour never decorates; it signals state.
- The wallpaper-derived palette contributes at most the accent *hue*
  (forced to terminal lightness/saturation). Surfaces never take wallpaper
  colours directly — that is the Tacit system's job. *(Open decision D1.)*
- No gradients, with one exception: density ramps (`░▒▓█`) for levels.
- Text on accent (selected blocks) uses the ground colour — reverse video.

## Typography

- Monospace everywhere (`JetBrains Mono` draft; alternatives: IBM Plex Mono,
  Fira Code). No proportional face anywhere in chrome.
- Scale (px): 11 meta · 13 body · 15 rows · 17 titles · 20–24 display (rare).
  Two weights only: regular and bold.
- Emphasis by case + brackets + inversion, in that order: UPPERCASE tracked
  labels for headings, `[bracketed]` for actions, reverse-video block for
  the selected/primary item. Italic/underline are not emphasis here.
- Numbers are tabular by construction (monospace). Times/dates keep the
  shell's existing formats, uppercased where the Tacit system already
  uppercases (weekday labels).

## Spacing & grid

- Keep the 4 px base grid (`Tacit.space` ladder unchanged).
- Text blocks align to a 2-character column rhythm: labels start at the
  same column within a panel; values right-align in shared columns.
- Padding is generous and *ruled*: content sits inside the border with one
  consistent inset per surface size (S/M/L), never ad-hoc per component.

## Shape & depth

- **Radius 0.** All rounding tokens collapse to 0 in this system. Corners
  are square; where a panel meets a screen edge it is flush, no coves.
- **Hairline rules everywhere structure exists:** 1 px solid borders on
  panels, wells and separators (box-drawing discipline — single weight).
  Major divisions may use a double rule only at window level, never inside.
- **Depth = three flat steps only:** ground → raised ground (+border) →
  reverse-video block (selected/active). No blur, no shadow, no sheen, no
  elevation ramp. If a component needs more separation, it gets a border
  or an inversion, not an effect.
- Block characters are geometry: `█` fills, `▀▄` halves, `░▒▓█` levels for
  meters, progress and image rendering (see 02-components).
