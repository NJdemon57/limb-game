# Knees & Elbows, Rifle, Tougher Creature, Small Steps — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Two-segment arms/legs with natural procedural animation, an automatic rifle, a creature
with 3× health, and automatic stepping over small ledges.

**Architecture:** `LimbBody` stays one-limb-per-arm/leg; `BodyRig` gives each arm/leg an upper and a
lower `VoxelPart` (lower pivot is a child of the upper pivot at the joint). `LimbMover` gains a
step-up pass shared by player and creature. The rifle is a held item whose attack is hitscan
through the existing `Attack.ray_limb`/`apply_hit`.

**Tech Stack:** Godot 4.8, GDScript, headless tests via `./run_tests.sh [filter]`.

**Spec:** `docs/specs/2026-12-12-joints-rifle-steps-design.md`

## Global Constraints

- Gameplay limb names stay `head torso arm_l arm_r leg_l leg_r`; `LimbBody` API unchanged except optional per-body health.
- Lower segment = the limb length's voxels minus the upper half: `upper = cells_y / 2`, `lower = cells_y - upper`.
- Step-up: 0.35 m walking/hopping, 0.15 m crawling/wriggling.
- Creature health: torso 300, head 90. Player: torso 100, head 30.
- Rifle: ~10 shots/s (cooldown 0.1 s), BULLET wound 1×1 hole depth 6, 12 vital damage, 30-round magazine, reload key T, 2.0 s reload, unlimited spare ammo, recoil up, spread 0.5°→3°.
- Perf test stays under its limit; web build loads without console errors.
- Every commit ends with the session attribution lines.

## Review Focus

1. A cut through the upper segment of a limb while the lower segment holds an item or an arrow: the falling piece carries them or drops them, no errors.
2. Death while a lower segment is already a stump (empty or freed): the ragdoll builds without null errors.
3. Step-up must not climb crates (≥0.8 m) or walls, and must not make the player pop up onto debris/items they walk into at speed.
4. Holding fire with the rifle across a reload, on death, and after dropping it: no shots while reloading or dead; ammo state belongs to the rifle item, so dropping and picking it up keeps the count.
5. First-person arm/hand point and the held item must follow the lower segment (forearm), not the upper.

---

### Task 1: Step up small ledges (player + creature) and flush ramp

**Files:** Modify `scripts/body/limb_mover.gd`, `scripts/world/room_builder.gd`. Test: `tests/test_limb_mover.gd`.

**Interfaces:** Produces `const STEP_UP := 0.35`, `const STEP_UP_LOW := 0.15`, `func _step_up(cb: CharacterBody3D, horiz: Vector3, delta: float, height: float) -> void` called inside `step()` before `move_and_slide()` when on floor and moving.

- [ ] Write tests (plain `CharacterBody3D` with the player's capsule r 0.35 h 1.8 on a floor, walking +Z into a box step, using `LimbMover.step` each physics frame):
  - `test_walks_up_small_step`: step 0.2 m high → after 2 s body y > 0.15 and it is past the step edge.
  - `test_blocked_by_crate`: box 0.8 m high → after 2 s y < 0.1.
  - `test_crawl_step_limit`: CRAWL mode, capsule r 0.3 h 0.6: 0.1 m step climbed, 0.25 m step blocks.
- [ ] Run `./run_tests.sh limb_mover` → the climb tests FAIL.
- [ ] Implement `_step_up`: if `cb.test_move(xf, horiz*delta)` collides with a near-vertical normal, try `xf` raised by `height` (test_move up must be free), move forward from there, then sweep down by `height`; if it lands on a floor-angle surface, set `cb.global_position` to the raised-and-forward-down position. Height by mode (WALK/HOP 0.35, else 0.15).
- [ ] Ramp: reposition the ramp box in `room_builder.gd` so its bottom top-edge is at floor level and its top edge meets the 1.5 m platform top without a lip (compute from 18° and length; extend length if needed).
- [ ] Run `./run_tests.sh limb_mover` and `./run_tests.sh room` → PASS. Commit.

### Task 2: Tougher creature

**Files:** Modify `scripts/body/limb_body.gd`, `scripts/creature/creature.gd`. Test: `tests/test_limb_body.gd`, `tests/test_creature.gd`.

**Interfaces:** `var max_hp := VITAL_HP.duplicate()` on `LimbBody`; `reset()` uses it. Creature sets `body.max_hp = {"head": 90.0, "torso": 300.0}` then `body.reset()` before building its rig. Creature `const HEALTH := {"head": 90.0, "torso": 300.0}`.

- [ ] Tests: `test_custom_max_hp` (`max_hp` torso 300, reset → hp torso 300, 299 damage alive, 1 more dead); `test_creature_has_triple_health` (spawned creature: hp torso 300, head 90; player still 100/30).
- [ ] Watch fail, implement, pass, commit.

### Task 3: Two-segment limbs in BodyRig (build, pose, wholeness)

**Files:** Modify `scripts/body/body_rig.gd`, `scripts/body/voxel_part.gd` (meta only), `scripts/player/player.gd` (held item on hand), tests that read limb geometry (`test_body_rig`, `test_combat`, `test_player`, `test_first_person`, `test_room`, `test_creature`).

**Interfaces (produced):**
- `func lower(l: String) -> Node3D` — the elbow/knee pivot (child of `part(l)`), or null.
- `func lower_voxel_part(l: String) -> VoxelPart` — the forearm/shin, or null.
- `func hand_point(l: String) -> Vector3` — world position of the far end of the limb (lower segment end; upper end if lower gone).
- `func segment_length(l: String, lower_seg: bool) -> float`.
- Pose keys accepted by `set_animation_pose`: `"elbow_l" "elbow_r" "knee_l" "knee_r"` → rotation of `lower(arm_l)` etc. `const JOINTS := {"elbow_l": "arm_l", "elbow_r": "arm_r", "knee_l": "leg_l", "knee_r": "leg_r"}`.
- Both segments' hitboxes have meta `limb` = the limb name and `segment` = `"upper"`/`"lower"`.
- `wholeness()` counts lower segments too.
- `Player._update_held_visual` attaches to `rig.lower(arm)` (fallback `part(arm)`), at the segment's end.

- [ ] Tests (`test_body_rig`): `test_limbs_have_two_segments` (each arm/leg: `voxel_part` and `lower_voxel_part` exist; upper cells y + lower cells y == the old single-part cell count, e.g. player leg 8 + 8); `test_knee_pose_bends_lower` (pose `{"knee_l": Vector3(-1,0,0)}` → `lower("leg_l").rotation.x == -1`, upper unchanged); `test_hand_point_is_end_of_forearm` (arm hanging: `hand_point("arm_r")` ≈ shoulder − (0, 0.7, 0) within one voxel); `test_wholeness_counts_lower`.
- [ ] Update existing tests that use `part(leg).to_global(0,-len,…)` as "the foot" to use `hand_point`, and ones carving a limb's end to carve `lower_voxel_part`.
- [ ] Watch new tests fail; implement in `build()`/`_add_part` (split arm/leg into upper + lower; lower anchored TOP at the knee/elbow pivot); pass; full suite green; commit.

### Task 4: Cutting rules per segment, detach and ragdoll with joints

**Files:** Modify `scripts/body/body_rig.gd`, `scripts/combat/attack.gd`. Test: `tests/test_body_rig.gd`, `tests/test_combat.gd`.

**Interfaces:** `func apply_wound_part(vp: VoxelPart, point: Vector3, dir: Vector3, kind: int) -> int` (the segment that was hit); `apply_wound(l, …)` stays, hitting the upper segment. `Attack.apply_hit` calls `apply_wound_part(vp, …)` for live parts. Upper grids use `end_attached(1)` (the bottom voxel layer must still be connected for the knee/elbow to hold): add `func end_attached(layers := END_LAYERS) -> bool` to `VoxelGrid`.

Rules (spec §1 Cutting):
- Lower hit: pieces fall; lower empty → free lower pivot, `disable_limb`; lower `end_attached()` false → `disable_limb`.
- Upper hit: pieces fall; if upper `end_attached(1)` false → the lower segment joins the loose piece that held the bottom layer as one RigidBody (two VoxelParts, two box colliders, lower keeps its relative transform), or falls alone if no such piece; then upper empty → `remove_limb` (no extra detach of the already-fallen lower), else `disable_limb`.
- `detach(l)` / `_to_rigid(l)` carry the lower segment inside the same RigidBody.
- `go_ragdoll`: each lower segment becomes its own RigidBody joined to its upper with a `HingeJoint3D` (axis = limb's local X; limits knee −140°..0°, elbow 0°..140°).

- [ ] Tests: `test_cut_shin_end_makes_stump`; `test_cut_through_thigh_drops_lower_with_piece` (a SWORD cut across the thigh's lower half until bottom layer separates → leg state STUMP or GONE, `lower("leg_l")` null, one debris RigidBody has two VoxelPart children); `test_cut_thigh_off_at_hip_drops_whole_leg_as_one_body`; `test_ragdoll_has_knee_and_elbow_hinges` (after `kill()`: 4 `HingeJoint3D` in the debris group, 10 rigid bodies); `test_dead_shin_still_cuttable`; `test_ragdoll_after_lower_lost` (destroy a lower segment, then kill → no engine errors, 9 bodies).
- [ ] Watch fail, implement, pass, full suite, commit.

### Task 5: Natural animation with knees and elbows

**Files:** Modify `scripts/body/procedural_anim.gd`, `scripts/player/player.gd` (FP arm + swing poses), `scripts/creature/creature.gd` (attack swing with elbow). Test: `tests/test_procedural_anim.gd`, `tests/test_first_person.gd`.

**Interfaces:** `ProceduralAnim.update(delta, mode, speed, on_floor, has, hip := 0.8, running := false)` returns pose with joint keys; joint keys are skipped when their limb is not in `has`. Player passes `running = _run_mult(...) > 1.0`. Knee bends are ≤ 0 (shin back), elbow bends ≥ 0 (forearm forward).

- [ ] Tests: `test_walk_knee_bends_on_forward_swing` (sample a walk cycle at speed 5: the knee is most bent (min x < −0.6) while its thigh swings forward, and > −0.25 while the thigh is behind); `test_standing_knees_soft` (idle: −0.25 < knee < −0.02); `test_run_bends_more_than_walk` (max |knee| running > walking); `test_elbows_bent_walking` (elbow x in 0.1..1.0); `test_airborne_knees_tucked` (on_floor false: both knees < −0.6); `test_joint_keys_skip_missing_limbs`; first person: `test_arm_held_forward_in_view` uses `rig.hand_point`, plus `test_first_person_forearm_points_forward` (forearm direction in camera space has −z dominant).
- [ ] Tune by eye with web screenshots (walk, run, stand, crawl, hop, first person).
- [ ] Watch fail, implement, pass, full suite, commit.

### Task 6: Automatic rifle

**Files:** Modify `scripts/combat/wound.gd` (BULLET), `scripts/items/item_data.gd` (`rifle()`, ammo), `scripts/items/pickup.gd` (shape + visual), `scripts/main.gd` (spawn), `scripts/player/player.gd` (auto fire, recoil, spread, reload, flash), `scripts/ui/hud.gd` (ammo), `project.godot` (`reload` on T, physical keycode 84). Test: `tests/test_wound.gd`, `tests/test_player.gd` (or new `tests/test_rifle.gd`).

**Interfaces:** `Wound.Kind.BULLET` → `{hole 1×1, depth 6}`. `ItemData.rifle()` id `"rifle"`, hands 1, `var ammo := 30`, `const MAG := 30`. Player: `ATTACKS.rifle = {"reach": 80.0, "cooldown": 0.1, "wound": Wound.Kind.BULLET, "damage": 12.0}`, `const RELOAD_TIME := 2.0`, `var reloading := 0.0`, `func fire_rifle() -> String` (one shot from the camera with current spread; returns the limb hit), `var spread := 0.5` (degrees). Holding `attack` fires repeatedly while held; other items keep the just-pressed behaviour.

- [ ] Tests: `test_bullet_wound_is_deep_narrow`; `test_rifle_auto_fires_while_held` (hold attack 1 s with rifle → ammo 30 → ≈20±2); `test_rifle_stops_when_empty_and_auto_reloads` (ammo 0 + fire → reloading > 0, no ammo change; after 2.1 s ammo 30); `test_reload_key`; `test_rifle_holes_creature` (creature in front, fire 5 shots → creature torso hp < 300 or voxels removed); `test_recoil_raises_pitch_and_recovers`; `test_spread_grows_and_shrinks`; `test_ammo_kept_on_drop_and_pickup`; `test_no_fire_when_dead`; `test_hud_shows_ammo` ("Rifle 30/30").
- [ ] Watch fail, implement, pass, full suite, commit.

### Task 7: Verify and ship

- [ ] `./run_tests.sh` full → all pass (perf included).
- [ ] `tools/export_web.sh`; screenshots: third-person walk/run, first-person arm with rifle, creature walking, the ramp; no console errors.
- [ ] Self-review of the whole branch diff (no subagents in this session); fix Critical/Important with a failing test first.
- [ ] Commit, push, publish the web build to the existing artifact.
