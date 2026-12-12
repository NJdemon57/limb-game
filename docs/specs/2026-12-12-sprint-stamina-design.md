# Sprint and Stamina — Design

Date: 2026-12-12 · Status: approved by the user · Size: small change

## Intent

The player can run for short bursts by spending stamina, shown on a bar. A player who has lost a leg hops faster than before, but every forward hop tires them. This makes a lost leg feel like a desperate struggle rather than just slower movement.

## User's decisions

- **Hold Shift to run** with a stamina bar.
- **One-leg hopping:** the wait between hops is halved, and every forward hop costs stamina (option A).
- **Stamina lasts about 8 hops** (12.5 per hop). It must not drain too fast.

## My calls (proposed and not objected to)

| Setting | Value |
|---|---|
| Run speed, two legs | 5 → 8 m/s (×1.6) |
| Run speed, crawling | ×1.5 |
| Run speed, wriggling | no running |
| Shift while hopping | nothing extra |
| Stamina | 100 |
| Running drain | 20 per second (about 5 s) |
| Refill | starts 1 s after the last spend, 15 per second |
| Out of breath | at 0; can't run or fast-hop again until back to 30 |
| Hop interval when empty | 3× the normal wait (0.35 → 1.05 s), free, never stuck; Space can't skip it (user's change) |
| Hop length | unchanged (stays as short as the user asked earlier) |

- **The bar:** thin, at the bottom centre. It's hidden when full, shows while stamina is below full, and is orange when out of breath.
- **R** refills stamina.

## Approaches

| | Approach | |
|---|---|---|
| **Chosen** | A `Stamina` object on the player. The shared mover gets a "fast hop" flag and reports when a forward hop happened. The player decides what stamina pays for. | Creatures keep the mover unchanged and use no stamina. |
| Rejected | Put stamina inside the mover. | Creatures would have stamina too, and the mover would mix input rules with physics. |

## Non-goals

- Creatures running or tiring.
- Jumping costing stamina on two legs.
- Wounds or bleeding lowering stamina (later).

## Plan

Each step is test first, then the code.

1. **`Stamina` class** (`scripts/body/stamina.gd`) with `tick`, `drain`, `spend`, `can_use` and `exhausted`.
   - Tests: drain to 0 makes it exhausted; it can't be used again until 30; refill waits 1 s; refill reaches full; 8 hops empty it.
2. **Mover changes:**
   - `step(..., fast_hop := false)` halves the hop interval.
   - A `hopped` flag is set when a forward hop happens.
   - Tests: fast hops come about twice as often as normal ones; the creature's default is unchanged.
3. **Player:**
   - New `sprint` input on Shift, with run speed by movement type.
   - Hop costs, exhaustion falling back to slow hops, and reset.
   - Tests: running covers more than 1.4× the walking distance; running stops after about 5 s; one-leg hopping makes 8 fast hops, then continues slower but never stops.
4. **HUD bar.**
   - Tests: hidden when full, visible after running, orange when exhausted.
5. **Finish:** full suite, web export, publish, push.
