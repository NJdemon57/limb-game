# Limb Prototype Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A playable Godot 4 web prototype where a player and one creature have voxel-style bodies that lose limbs, movement and item use adapt to what's left, and death turns the body into a ragdoll.

**Architecture:** Pure logic (limb state, locomotion profiles, hands/items) lives in small `RefCounted` scripts with unit tests. A `BodyRig` node builds the box-part visuals, plays procedural animation, detaches limbs as rigid bodies and converts the body to a jointed ragdoll on death. `Player` and `Creature` are `CharacterBody3D`s that own a `LimbBody` + `BodyRig`. The room is built in code.

**Tech Stack:** Godot 4.8-stable, GDScript, Compatibility renderer (required for web), headless test runner written in GDScript (no plugins), Playwright for screenshots of the web build.

**Spec:** `docs/specs/2026-12-12-limb-prototype-design.md`

## Global Constraints

- Godot `4.8-stable`, binary at `/opt/godot/godot`; renderer `gl_compatibility`.
- Project root `/home/user/limb-game`; git repo, commit after each task.
- Limb names (exact, everywhere): `head`, `torso`, `arm_l`, `arm_r`, `leg_l`, `leg_r`.
- Limb HP: head 30, torso 100, arm 40, leg 50. Losing `head` or `torso` = death.
- Locomotion modes: `WALK` (2 legs), `HOP` (1 leg), `CRAWL` (0 legs, ≥1 arm), `WRIGGLE` (0 legs, 0 arms).
- Items: bow needs 2 hands, stick needs 1.
- Alive = procedural animation, never ragdoll. Dead = jointed physics ragdoll that persists and can be pushed.
- Web export with thread support OFF (must run without SharedArrayBuffer).
- Test command: `/opt/godot/godot --headless --path /home/user/limb-game --script res://tests/run_tests.gd` → exits 0 and prints `ALL TESTS PASSED`.

## Review Focus

1. Removing an already-removed limb, or damaging a missing limb → no-op, no double signal, no crash. (Task 2 test `test_remove_twice_is_noop`)
2. Losing an arm while holding a 2-hand bow → bow is dropped automatically; losing last arm drops anything. (Task 3 test `test_losing_arm_drops_bow`)
3. Damage/debug keys after death → ignored; no limb detaches from a ragdoll via the alive path. (Task 2 `test_dead_ignores_damage`, Task 6 `test_dead_player_ignores_input`)
4. Reset after death → ragdoll pieces and dropped limbs are cleaned up, full body restored, controls work again. (Task 6 `test_reset_restores_body`)
5. Creature with no legs and no arms → still moves (wriggle) toward the player slowly, doesn't freeze or fly. (Task 8 `test_wriggle_creature_still_approaches`)

---

### Task 1: Godot install, project skeleton, test runner

**Files:**
- Create: `project.godot`, `scenes/main.tscn`, `scripts/main.gd`, `tests/run_tests.gd`, `tests/test_case.gd`, `tests/test_smoke.gd`, `.gitignore`

**Interfaces:**
- Produces: `TestCase` (`tests/test_case.gd`, `extends RefCounted`) with `assert_eq(a, b, msg := "")`, `assert_true(c, msg := "")`, `assert_false(c, msg := "")`, `assert_near(a: float, b: float, eps := 0.001, msg := "")`, and a `tree: SceneTree` property set by the runner. Test files `extends TestCase`, methods named `test_*`; async tests may `await tree.physics_frame`.
- Produces: runner discovers `res://tests/test_*.gd`, runs each `test_*`, prints `PASS/FAIL name`, ends with `ALL TESTS PASSED` (exit 0) or `N FAILED` (exit 1).

- [ ] **Step 1:** Download `Godot_v4.8-stable_linux.x86_64.zip` from GitHub releases into `/opt/godot`, symlink to `/opt/godot/godot`; `godot --version` prints `4.8.stable`.
- [ ] **Step 2:** Create `project.godot` (name "Limb Prototype", main scene `res://scenes/main.tscn`, renderer `gl_compatibility`, input actions `move_forward/back/left/right` WASD, `jump` Space, `attack` LMB, `pickup` E, `drop` Q, `cut_arm_l` 1, `cut_arm_r` 2, `cut_leg_l` 3, `cut_leg_r` 4, `cut_head` 5, `kill` K, `reset` R), empty `main.tscn` with `main.gd`, `.gitignore` (`.godot/`, `build/`). `git init`.
- [ ] **Step 3:** Write `tests/test_smoke.gd` with `test_truth(): assert_true(true)` and `test_fails_on_purpose()` that asserts false; run runner → output shows 1 FAIL, exit 1. Then delete `test_fails_on_purpose`; run → `ALL TESTS PASSED`, exit 0.
- [ ] **Step 4:** Commit `chore: godot project skeleton and test runner`.

### Task 2: LimbBody state + locomotion profiles

**Files:**
- Create: `scripts/body/limb_body.gd`, `scripts/body/locomotion.gd`, `tests/test_limb_body.gd`, `tests/test_locomotion.gd`

**Interfaces:**
- Produces `LimbBody` (`class_name LimbBody extends RefCounted`):
  - `const LIMBS := ["head","torso","arm_l","arm_r","leg_l","leg_r"]`, `const MAX_HP := {...}` per Global Constraints
  - `signal limb_lost(limb: String)`, `signal died`
  - `var alive: bool`, `func has_limb(l: String) -> bool`, `func hp(l: String) -> float`
  - `func damage(l: String, amount: float) -> void` (limb lost at hp ≤ 0)
  - `func remove_limb(l: String) -> bool` (false if already gone or dead)
  - `func leg_count() -> int`, `func arm_count() -> int`
  - `func locomotion_mode() -> int` returning `Locomotion.Mode`
  - `func kill() -> void`, `func reset() -> void`
- Produces `Locomotion` (`class_name Locomotion extends RefCounted`):
  - `enum Mode { WALK, HOP, CRAWL, WRIGGLE }`
  - `static func mode_for(legs: int, arms: int) -> int`
  - `static func profile(mode: int) -> Dictionary` keys `speed`, `jump_velocity`, `hop_interval` (s, 0 if none), `body_height` (torso center height above floor). Values: WALK 5.0/5.0/0/1.0, HOP 2.6/3.2/0.45/1.0, CRAWL 1.2/0/0/0.35, WRIGGLE 0.5/0/0/0.25.

- [ ] **Step 1:** Write tests: `test_full_body_walks`, `test_one_leg_hops`, `test_no_legs_crawls`, `test_no_limbs_wriggles`, `test_damage_removes_limb_at_zero` (leg_l takes 50 → `limb_lost("leg_l")` emitted once, `has_limb` false), `test_remove_twice_is_noop` (second `remove_limb` returns false, signal count stays 1), `test_head_loss_kills` (`died` emitted, `alive` false), `test_dead_ignores_damage`, `test_reset_restores_all`, `test_profiles_slow_down` (speed WALK > HOP > CRAWL > WRIGGLE > 0).
- [ ] **Step 2:** Run → FAIL (classes missing).
- [ ] **Step 3:** Implement both scripts.
- [ ] **Step 4:** Run → `ALL TESTS PASSED`.
- [ ] **Step 5:** Commit `feat: limb state and locomotion profiles`.

### Task 3: Hands and items

**Files:**
- Create: `scripts/items/item_data.gd`, `scripts/items/hands.gd`, `tests/test_hands.gd`

**Interfaces:**
- Consumes `LimbBody` (Task 2).
- Produces `ItemData` (`class_name ItemData extends Resource`): `@export var id: String`, `@export var hands_required: int`; `static func bow() -> ItemData` (`"bow"`, 2), `static func stick() -> ItemData` (`"stick"`, 1).
- Produces `Hands` (`class_name Hands extends RefCounted`): `func _init(body: LimbBody)`, `var held: ItemData`, `signal dropped(item: ItemData)`, `func can_hold(item: ItemData) -> bool`, `func pick_up(item: ItemData) -> bool`, `func drop() -> ItemData`. Hands listens to `body.limb_lost` and auto-drops when `arm_count() < held.hands_required`.

- [ ] **Step 1:** Write tests: `test_two_arms_can_hold_bow`, `test_one_arm_cannot_pick_bow`, `test_one_arm_can_hold_stick`, `test_no_arms_holds_nothing`, `test_losing_arm_drops_bow` (`dropped` emitted with bow, `held` null), `test_losing_one_arm_keeps_stick`, `test_dead_cannot_pick_up`.
- [ ] **Step 2:** Run → FAIL.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** Run → PASS.
- [ ] **Step 5:** Commit `feat: hands and two-handed item rules`.

### Task 4: BodyRig — voxel visuals, limb detach, ragdoll

**Files:**
- Create: `scripts/body/body_rig.gd`, `tests/test_body_rig.gd`

**Interfaces:**
- Consumes `LimbBody`.
- Produces `BodyRig` (`class_name BodyRig extends Node3D`):
  - `@export var color: Color`, `@export var scale_factor := 1.0` (creature uses bigger/different proportions via `proportions: Dictionary` override of part sizes)
  - `func build(body: LimbBody) -> void` — creates one `Node3D` pivot per limb (pivot at joint: hip/shoulder/neck), each with a voxel-looking mesh (box made of a grid texture or a few stacked boxes) and an `Area3D` hitbox on collision layer 4 with metadata `limb` = name and `owner_body` = the LimbBody. Connects to `limb_lost` and `died`.
  - `func part(l: String) -> Node3D` (null once detached)
  - `func detach(l: String) -> RigidBody3D` — called on `limb_lost`; removes the pivot, spawns a `RigidBody3D` with the same mesh/transform into `get_tree().current_scene` (group `"debris"`), gives it a small outward impulse, returns it.
  - `func go_ragdoll() -> Array[RigidBody3D]` — called on `died`; converts every remaining part into a `RigidBody3D` (group `"debris"`), connects each limb to the torso with a `ConeTwistJoint3D` (head/arms/legs) at the joint position with sensible swing/twist limits, carries over the current velocity, hides the live rig. Returns the bodies.
  - `func set_animation_pose(pose: Dictionary) -> void` — applies `{limb: Vector3 euler_radians}` plus key `"root_offset": Vector3` (used by Task 5).
- Ragdoll parts and debris are on layer 3 and collide with world (layer 1), each other and characters (layer 2), so a walking player pushes them (Player applies a small push impulse to `debris` bodies it touches, since CharacterBody3D doesn't push rigid bodies by itself).

- [ ] **Step 1:** Write tests (they add the rig to `tree.root`, await physics frames): `test_build_creates_all_parts`, `test_hitboxes_have_limb_meta`, `test_detach_spawns_rigidbody_and_removes_part` (after `remove_limb("arm_l")`: `part("arm_l") == null`, one node in group `debris`), `test_ragdoll_has_joints` (full body killed → 6 rigid bodies, 5 joints), `test_ragdoll_with_missing_leg` (leg removed then killed → 5 bodies, 4 joints), `test_ragdoll_falls` (after 60 physics frames torso body y is lower than at death).
- [ ] **Step 2:** Run → FAIL.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** Run → PASS.
- [ ] **Step 5:** Commit `feat: voxel body rig with limb detach and ragdoll`.

### Task 5: Procedural animation

**Files:**
- Create: `scripts/body/procedural_anim.gd`, `tests/test_procedural_anim.gd`

**Interfaces:**
- Consumes `Locomotion.Mode`, `BodyRig.set_animation_pose`.
- Produces `ProceduralAnim` (`class_name ProceduralAnim extends RefCounted`):
  - `var phase: float`
  - `func update(delta: float, mode: int, horizontal_speed: float, on_floor: bool, has: Dictionary) -> Dictionary` — `has` is `{limb: bool}`; returns a pose dict for `set_animation_pose`.
- Pose rules (must look weighty, not robotic: ease with `sin`, body sway, blend toward idle when speed ≈ 0 with smoothing):
  - WALK: legs swing opposite (±0.6 rad at full speed), arms counter-swing, slight torso bob (2 bobs per stride) and sway.
  - HOP: remaining leg bends/extends with hop cycle, torso leans toward missing side (~0.2 rad), arms flail out for balance, root bounces.
  - CRAWL: torso pitched forward ~-1.3 rad (lying), arms alternate reaching forward and pulling back, root low (`body_height` 0.35), stumps drag.
  - WRIGGLE: torso lying, rolls side-to-side ±0.4 rad with slow phase, root low.
  - Missing limbs are skipped (no key in pose).

- [ ] **Step 1:** Write tests: `test_idle_pose_is_still` (speed 0 for 1s → leg angles near 0), `test_walk_legs_opposite` (leg_l.x ≈ -leg_r.x during walk), `test_phase_advances_with_speed` (faster speed → larger phase change), `test_hop_leans_to_missing_side`, `test_crawl_body_is_low` (`root_offset.y` < 0 relative to standing and torso pitch < -1.0), `test_missing_limbs_not_in_pose`, `test_pose_is_smooth` (no single-frame jump > 0.3 rad at 60 fps).
- [ ] **Step 2:** Run → FAIL.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** Run → PASS.
- [ ] **Step 5:** Commit `feat: procedural animation for walk, hop, crawl, wriggle`.

### Task 6: Player, camera, room, debug keys, HUD

**Files:**
- Create: `scripts/player/player.gd`, `scripts/world/room_builder.gd`, `scripts/ui/hud.gd`, `tests/test_player.gd`
- Modify: `scripts/main.gd`

**Interfaces:**
- Consumes Tasks 2–5.
- Produces `Player` (`class_name Player extends CharacterBody3D`): `var body: LimbBody`, `var hands: Hands`, `var rig: BodyRig`, `var anim: ProceduralAnim`; third-person `SpringArm3D` + `Camera3D`, mouse look (captured on click); movement uses `Locomotion.profile(body.locomotion_mode())`; HOP moves in bursts every `hop_interval` (forward impulse + small jump while input held), CRAWL/WRIGGLE capsule shrinks to `body_height`. Debug actions call `body.remove_limb`/`body.kill`; `reset` calls `reset_player()` which frees `debris` group, rebuilds rig, restores body. `func reset_player() -> void`.
- Produces `RoomBuilder.build(parent: Node3D) -> void`: 20×20 m grey floor, 4 m walls, a few crates and a ramp, lights, `WorldEnvironment` (dim, slightly foggy — hint of atmosphere).
- Produces HUD: limb diagram (6 squares, red when lost), mode name, held item, controls cheat sheet.
- Items on floor: `Pickup` `Area3D` nodes (bow, stick) created by `main.gd`; `pickup` action picks the nearest within 2 m via `hands.pick_up`; dropped items respawn as `Pickup` at player's feet.

- [ ] **Step 1:** Write tests (instantiate main scene in tree, drive with `Input.action_press`/`action_release`, await frames): `test_walk_moves_forward`, `test_one_leg_slower_than_two` (distance over 2 s), `test_no_legs_body_low` (capsule height < 0.8), `test_kill_becomes_ragdoll` (rig hidden, ≥1 `debris` body), `test_dead_player_ignores_input` (position unchanged by input after kill, except ragdoll), `test_reset_restores_body` (debris group empty, all limbs, walking works), `test_player_pushes_debris` (a severed limb in front of the player moves after the player walks into it).
- [ ] **Step 2:** Run → FAIL.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** Run → PASS.
- [ ] **Step 5:** Commit `feat: playable player with debug limb keys and test room`.

### Task 7: Hitting limbs (melee + bow)

**Files:**
- Create: `scripts/combat/attack.gd`, `scripts/combat/arrow.gd`, `tests/test_combat.gd`
- Modify: `scripts/player/player.gd`

**Interfaces:**
- Consumes `BodyRig` hitboxes (layer 4, meta `limb`, `owner_body`).
- Produces `Attack.melee(from: Node3D, origin: Vector3, dir: Vector3, reach: float, damage: float, exclude: LimbBody) -> String` (returns limb hit or `""`), using a ray query with `collide_with_areas = true`, mask 4. Unarmed punch 10 dmg (needs ≥1 arm), stick 25 dmg; no arms → headbutt 8 dmg.
- Produces `Arrow` (`RigidBody3D`, speed 30 m/s, 35 dmg on first hitbox, then sticks/frees after 5 s). Bow fires only with 2 arms (guaranteed by Hands).

- [ ] **Step 1:** Write tests: `test_melee_hits_named_limb` (target rig placed 1 m ahead, ray at its leg height → returns `"leg_l"` or `"leg_r"`, its hp reduced), `test_melee_misses_beyond_reach`, `test_melee_ignores_self`, `test_arrow_damages_limb`, `test_repeated_hits_sever_limb` (5 stick hits on a leg → limb lost, debris spawned).
- [ ] **Step 2:** Run → FAIL.
- [ ] **Step 3:** Implement and wire to `attack` action in Player (aim from camera center).
- [ ] **Step 4:** Run → PASS.
- [ ] **Step 5:** Commit `feat: limb-targeted melee and bow`.

### Task 8: Creature

**Files:**
- Create: `scripts/creature/creature.gd`, `tests/test_creature.gd`
- Modify: `scripts/main.gd` (spawn one creature in far corner)

**Interfaces:**
- Consumes Tasks 2–5, 7.
- Produces `Creature` (`class_name Creature extends CharacterBody3D`): own `LimbBody`, `BodyRig` (darker color, longer arms, hunched proportions), `ProceduralAnim`; `var target: Node3D`; chases target with speed from `Locomotion.profile` × 0.9; attacks with `Attack.melee` (15 dmg, 1.2 s cooldown, reach 1.4 m) aimed at a random existing limb of the target (so it can tear off the player's limbs); dies → ragdoll; stops chasing dead target.

- [ ] **Step 1:** Write tests: `test_creature_approaches_player`, `test_creature_slower_without_legs`, `test_wriggle_creature_still_approaches` (all arms+legs removed → distance to player shrinks over 4 s, y stays within 0.5 m of floor), `test_creature_damages_player_limb`, `test_creature_dies_to_ragdoll`, `test_creature_stops_on_dead_target`.
- [ ] **Step 2:** Run → FAIL.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** Run → PASS.
- [ ] **Step 5:** Commit `feat: limb-damageable creature that chases and tears limbs`.

### Task 9: Web export, visual check, publish

**Files:**
- Create: `export_presets.cfg` (Web preset, threads off, output `build/web/index.html`)

- [ ] **Step 1:** Install 4.8 export templates (web only) to `~/.local/share/godot/export_templates/4.8.stable/`.
- [ ] **Step 2:** `godot --headless --export-release "Web" build/web/index.html` → files exist; note `index.wasm` size.
- [ ] **Step 3:** Serve `build/web` locally, open in Playwright Chromium, wait for game start, take screenshots at: start, after pressing 3 (one leg, walking), after 3+4 (crawl), after K (ragdoll). Look at them; fix anything that looks wrong (floating parts, broken joints, invisible body). No console errors.
- [ ] **Step 4:** Run full test suite → `ALL TESTS PASSED`.
- [ ] **Step 5:** Publish `build/web` as a private artifact (multi-file; if a file exceeds the 32 MiB per-file limit, ship a zipped build + instructions instead) and commit `chore: web export preset`.
