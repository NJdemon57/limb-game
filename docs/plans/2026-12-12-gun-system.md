# Gun system — Plan

**Spec:** `docs/specs/2026-12-12-gun-system-design.md`

1. **GunData + model** — `scripts/items/gun_data.gd` (`GunData`: stats, `parts`, `muzzle`,
   `sight_rear`, `sight_front`, `pickup_size`; registry `by_id`, `is_gun`, `register`,
   `unregister`; `rifle()`). `ItemData.by_id` fills ammo for guns. `Pickup.make_visual` builds
   guns from `parts` and adds `Muzzle`, `SightRear`, `SightFront` markers. HUD ammo line generic.
2. **Gun component** — `scripts/combat/gun.gd` (`Gun`: `equip(item)`, `holding()`,
   `tick(delta, trigger, aim, from, dir)`, `fire(from, dir)`, `shoot(from, point, spread)`,
   `start_reload()`, `current_spread()`, `kicked(pitch)` signal, flash at `muzzle`).
   Player uses it instead of its rifle code; tests in `tests/test_rifle.gd` move to the new API.
3. **ADS** — `aim` action (right mouse). FOV, spring arm, move speed, crosshair, FP sight
   placement, arm pose. Tests `tests/test_gun.gd`.
4. Full suite, web screenshots (FP ADS, TP ADS, flash), commit, push, publish.
