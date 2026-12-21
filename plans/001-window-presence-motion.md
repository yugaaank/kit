# 001 — Make window presence motion visible and controlled

- **Status**: DONE
- **Commit**: e06863f
- **Severity**: HIGH
- **Category**: Easing and duration
- **Estimated scope**: 2 files across the Kit and eswm repositories

## Problem

Kit's installer writes an eswm animation configuration that makes the window
presence effect hard to perceive:

~~~lua
-- install.sh:531-535
es.config({
    animation = {
        open_ms = 480, close_ms = 360, move_ms = 380, workspace_ms = 300,
        popin_open = 0.96, popin_close = 0.96,
    },
})
~~~

The active eswm configuration repeats the same values:

~~~lua
-- ~/.config/eswm/config.lua:301-309
es.config({
    animation = {
        open_ms = 480,
        close_ms = 360,
        move_ms = 380,
        workspace_ms = 300,
        popin_open = 0.96,
        popin_close = 0.96,
    },
})
~~~

popin_open = 0.96 means the window begins at 96% of its final size, so the
scale travel is only 4%. The compositor then applies an overshooting curve:

~~~rust
// eswm/src/anim.rs:513-517
pub fn presence_scale(transition: Presence, progress: f32, popin: f32) -> f32 {
    match transition {
        Presence::Opening => lerp_unclamped(popin, 1.0, expressive_default_spatial(progress)),
        Presence::Closing => lerp_unclamped(1.0, popin, expressive_reverse(progress)),
    }
}
~~~

The current curve can exceed 1.0 during both directions. That combination
produces a transition that is too subtle at the start and not fully controlled
at the finish.

Apple's Motion guidance says custom motion should be purposeful, brief, precise,
and cancellable. It does not publish a numeric macOS window-opening curve, so
the target below is an implementation judgment based on Apple's guidance and
the repo's existing compositor API. See Apple's [Motion guidance](https://developer.apple.com/design/human-interface-guidelines/motion)
and [Windows guidance](https://developer.apple.com/design/human-interface-guidelines/windows).

## Target

Use a clearly visible but restrained presence transition:

- Open duration: 420 ms
- Close duration: 300 ms
- Open scale: 0.92 -> 1.0
- Close scale: 1.0 -> 0.92
- Alpha: keep the existing fade behavior
- Scale curve: monotonic ease-out with no overshoot
- Reversal: a new open or close action must start from the current rendered
  scale and alpha instead of restarting from the endpoint

In eswm/src/anim.rs, add a monotonic helper using the audit's exact UI
ease-out curve:

~~~rust
/// Strong ease-out for window presence motion. It reaches the endpoint without
/// overshooting, so the frame settles once.
pub fn window_presence_ease(t: f32) -> f32 {
    cubic_bezier(0.23, 1.0, 0.32, 1.0, t)
}
~~~

Use window_presence_ease in presence_scale for both directions. Keep
presence_alpha unchanged unless feel testing shows that the fade ends before
the scale. The scale calculation should remain endpoint-safe:

~~~rust
Presence::Opening => lerp_f32(popin, 1.0, window_presence_ease(progress)),
Presence::Closing => lerp_f32(1.0, popin, window_presence_ease(progress)),
~~~

Set the configuration values in both places:

~~~lua
open_ms = 420,
close_ms = 300,
popin_open = 0.92,
popin_close = 0.92,
~~~

install.sh must write these values for a fresh config. Its existing-config
path must update Kit-owned animation values when they are still the previous
Kit values 480, 360, 0.96, and 0.96, while preserving unrelated user-authored
animation settings.

## Repo conventions to follow

- eswm keeps animation math in eswm/src/anim.rs, with unit tests beside the
  implementation.
- Kit keeps eswm defaults in install.sh and uses Lua es.config.
- The current compositor has cubic-bezier helpers in eswm/src/anim.rs,
  including ease_out_quint and cubic_bezier.
- Do not add a new animation library or dependency.

## Steps

1. In eswm/src/anim.rs, add window_presence_ease with
   cubic_bezier(0.23, 1.0, 0.32, 1.0, t).
2. Replace the two expressive_default_spatial calls in presence_scale with
   the monotonic helper and use clamped interpolation through lerp_f32.
3. Update the presence-motion unit tests so they verify that opening and
   closing never exceed 1.0, begin at 0.92 or 1.0, and end exactly at 1.0
   or 0.92.
4. Update install.sh fresh-config values to 420, 300, 0.92, and 0.92.
5. Add a narrowly scoped migration in install.sh that changes only the
   previous Kit-generated tuple open_ms = 480, close_ms = 360,
   popin_open = 0.96, popin_close = 0.96. Leave custom animation tables
   untouched.
6. Run eswm's tests and shell syntax checks.

## Boundaries

- Do not change workspace, move, resize, minimize, or restore timings.
- Do not change alpha behavior unless the feel check proves the fade and scale
  visibly separate.
- Do not change window geometry, input routing, or title-bar behavior.
- Do not modify Kit's drawer animation.
- Do not overwrite unrelated changes already present in the eswm worktree.

## Verification

- **Mechanical**

  - cargo test anim
  - cargo test
  - bash -n install.sh
  - luac -p ~/.config/eswm/config.lua
  - git diff --check

- **Feel check**

  - Open a normal application window and confirm the first visible frame is
    clearly smaller than the final frame, around 92%.
  - Confirm the window reaches full size once without a swell or bounce.
  - Close the same window and confirm it shrinks toward the same 92% endpoint
    while fading.
  - Trigger open and close rapidly and confirm the motion reverses from its
    current state without jumping back to 92% or 100%.
  - Test a floating window, a tiled window, and a maximized window.
  - Test with reduced-motion settings if eswm exposes them. The transition
    must remain optional and must not carry essential state by motion alone.

- **Done when**

  - The window motion is visible at normal speed.
  - Opening and closing use the same spatial language in reverse.
  - Neither direction overshoots its endpoint.
  - Rapid reversal does not restart from an endpoint.
