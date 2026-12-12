# Swings & Hit Reactions — Plan

**Spec:** `docs/specs/2026-12-12-swings-hit-reactions-design.md`

1. **Hit reactions** — `scripts/body/hit_reaction.gd` (`HitReaction`: per-pose-key damped
   springs; `push(key, impulse: Vector3)`, `update(delta)`, `apply(pose)`), `Wound.FEEL`
   (per kind: twitch, knock, stagger), `BodyRig.react(vp, point, dir, kind)` (torque from the hit
   about the part's pivot, share to the torso; emits `reacted(point, dir, strength)`),
   `LimbMover.knock(cb, impulse, stagger)` (stagger ignores steering), call from
   `Attack.apply_hit`; push debris rigid bodies; player camera jolt.
   Tests `tests/test_hit_reaction.gd`.
2. **Swings** — `scripts/combat/swing.gd` (`Swing`: profile per attack kind, `advance(delta)`
   returns true on the strike frame, `pose(base)`), player uses it: hit at the strike moment,
   alternating sides, FP and TP poses. Tests `tests/test_swing.gd`.
3. Full suite, web screenshots, commit, push, publish.
