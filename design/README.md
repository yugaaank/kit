# Design systems

This directory holds the shell's design systems as written rules + tokens.
The shell ships **two toggleable looks** over the same layout and behaviour:

| System | Folder | Character |
|---|---|---|
| Tacit (current) | — (the `Tacit`/`Appearance` tokens in `modules/common/`) | Frosted glass surfaces, wallpaper-derived palette, rounded corners, spring motion |
| Terminal Edgy | `terminal-edgy/` | TTY output device: monospace, ruled boxes, block/reverse-video emphasis, flat near-black grounds, stepped motion |

Toggle contract (full plan: `terminal-edgy/05-toggle-architecture.md`):

- One config choice — `appearance.design: "tacit" | "terminal-edgy"` — switches
  the token layer every surface already reads (`Tacit`/`Appearance` roles).
  Layout, behaviour, animations' *structure* and data do not change; only
  values (colour, type, radius, spacing) and a few conditional renderings
  (borders, block meters, ASCII art) change.
- Switching is live (QML bindings), no restart, no separate theme files per
  surface. Components must never hard-code a look: if a value isn't a token,
  it isn't part of either system.
- A surface that cannot yet express the other system renders with the
  nearest token mapping and is listed as pending in
  `terminal-edgy/04-surfaces.md` — never silently half-skinned.

## Index

- `terminal-edgy/01-foundations.md` — colour, type, spacing, shape & depth rules
- `terminal-edgy/02-components.md` — buttons, lists, toggles, sliders, cards, imagery
- `terminal-edgy/03-motion.md` — stepped motion rules
- `terminal-edgy/04-surfaces.md` — per-surface application + toggle behaviour
- `terminal-edgy/05-toggle-architecture.md` — how the toggle is built, migration order, validation
- `terminal-edgy/tokens/terminal-edgy.toml` — machine-readable token values

Status: **draft rules, no shell code yet.** Implementation starts only after
the open decisions in `05-toggle-architecture.md` are settled.
