# Voxel Bodies Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace every solid body-part box with a carvable 5 cm voxel grid. Weapons carve shaped wounds. A limb falls off where it is cut through, and a lost hand or foot disables the limb. Dead bodies and loose pieces stay carvable. A knife and a sword are added.

**Architecture:** A data class `VoxelGrid` holds one part's cells and answers carve, split, end-attached and ray queries. `VoxelPart` (a Node3D) wraps a grid with its generated mesh and box hitbox, and is used the same way on live bodies and on debris. `BodyRig` builds `VoxelPart`s and turns split-off cells into debris. `Attack` walks rays through grids and applies `Wound` shapes.

**Tech Stack:** Godot 4.8, GDScript, gl_compatibility renderer, headless test runner (`./run_tests.sh [filter]`).

**Spec:** `docs/specs/2026-12-12-voxel-bodies-design.md`

## Global Constraints

- **Voxel size:** `BodyRig.VOXEL := 0.05`. Every part size is a multiple of 0.05.
- **Physics layers:** unchanged. World 1, characters 2, debris 4, hitbox 8.
- **Health:** arms and legs have no health. Head 30 and torso 100 keep it.
- **`LimbBody.has_limb(l)` means "functional"**, so existing callers keep working.
- **Wound table, in voxels:**

  | Wound | Shape | Depth |
  |---|---|---|
  | KNIFE | slash, length 5 | 2 |
  | SWORD | slash, length 9 | 3 |
  | CLAW | 3 slashes, length 5, spaced 2 | 2 |
  | BITE | 2×2 hole | 2 |
  | ARROW | 1×1 hole | 5 |
  | BLUNT | disc, radius 2 | 1 |

- **Speed:** carving and rebuilding a full torso averages under 2 ms.
- **The suite:** `./run_tests.sh` stays fully green. Every engine error fails a test.
- **Commits:** end with the session's Co-Authored-By and Claude-Session trailers.

## Review Focus

1. Off-centre hits leave a sliver; the limb must stay attached until the sliver is cut (no severing without a visible cut-through).
2. A ray that enters a hitbox through a hole must continue to the next hitbox or wall. It must not stop on the box.
3. Hitting a dead body or a loose piece must never change the dead body's state or raise errors, including when the piece is reduced to nothing.
4. R after heavy carving restores full grids on both the player and the creature, and no orphan pieces remain.
5. An item is dropped exactly when the arm holding it loses its hand, not when the arm is merely wounded.

---

### Task 1: VoxelGrid

**Files:**
- Create: `scripts/body/voxel_grid.gd`
- Test: `tests/test_voxel_grid.gd`

**Interfaces:**
- Produces: `class_name VoxelGrid extends RefCounted`
  - Anchors: `enum Anchor { TOP, BOTTOM, NONE }`
  - Fields: `size: Vector3i`, `anchor: int`, `root_size: Vector3i` (the original part's size), `offset: Vector3i` (this grid's cell 0 inside the original part)
  - `_init(s: Vector3i, a := Anchor.NONE)`: creates a full grid with `root_size = s` and `offset = 0`
  - `is_solid(c: Vector3i) -> bool`: false outside the bounds
  - `count() -> int`
  - `carve(cells: Array) -> int`: returns the number of cells removed
  - `split_disconnected() -> Array`: returns VoxelGrids
    - The connected set is kept: cells 6-connected to the anchor layer (TOP: y = size.y-1; BOTTOM: y = 0). With anchor NONE, the largest component is kept.
    - Each other component becomes a new grid, cropped to its bounds, with anchor NONE, the same `root_size`, and `offset = this.offset + its min corner`.
    - Those cells are removed from this grid.
  - `end_attached() -> bool`: true if any solid cell in the 3 layers furthest from the anchor exists. Always true for NONE. Call it after a split.
  - `is_skin_face(c: Vector3i, n: Vector3i) -> bool`: true when `offset + c + n` lies outside `[0, root_size)`
  - `raycast(origin: Vector3, dir: Vector3, max_t: float) -> Dictionary`: `{cell: Vector3i, normal: Vector3i, t: float}` or `{}`
    - Works in voxel units, where cell i spans [i, i+1].
    - Uses an Amanatides–Woo walk, after clipping the ray to the grid's box.
  - `cell_center(c: Vector3i) -> Vector3`: in voxel units, `Vector3(c) + 0.5`

- [ ] **Step 1: Write the failing tests** in `tests/test_voxel_grid.gd`:
  - `test_full_grid_count`: `VoxelGrid.new(Vector3i(4,14,4)).count() == 224`
  - `test_carve_counts_only_solid`: carving the same cell twice returns 1 and then 0
  - `test_split_drops_part_below_cut`: on a 4×14×4 TOP grid, carve the whole layer y=5.
    - `split_disconnected()` returns 1 grid of 4×5×4 with `offset.y == 0`.
    - The original keeps 4×8×4 = 128 cells.
    - `end_attached()` is false.
  - `test_partial_cut_keeps_limb`: carve layer y=5 except one cell; the split returns `[]` and `end_attached()` is true
  - `test_none_anchor_keeps_largest`: a 2×10×2 NONE grid cut at y=2; the split returns the 2×2×2 piece and 64 cells remain
  - `test_raycast_hits_first_solid` and `test_raycast_passes_through_hole`:
    - The ray goes from (−1, 7.5, 2.5) along +X.
    - It hits cell (0,7,2) with normal (−1,0,0).
    - After cells (x,7,2) for x 0..3 are carved, it returns `{}`.
  - `test_skin_face`: on a full grid, the face (0,0,0)/(−1,0,0) is skin and (1,0,0)/(−1,0,0) is not

- [ ] **Step 2: Run** `./run_tests.sh test_voxel_grid`. Expected: FAIL (VoxelGrid not found).
- [ ] **Step 3: Implement** `scripts/body/voxel_grid.gd`. Use a `PackedByteArray` indexed by `x + size.x*(y + size.y*z)` and an iterative flood fill with an array stack.
- [ ] **Step 4: Run** `./run_tests.sh test_voxel_grid`. Expected: all PASS.
- [ ] **Step 5: Commit** `feat: VoxelGrid with carve, split, end check and ray walk`

### Task 2: Mesher and Wound shapes

**Files:**
- Create: `scripts/body/voxel_mesher.gd`, `scripts/combat/wound.gd`
- Test: `tests/test_voxel_mesher.gd`, `tests/test_wound.gd`

**Interfaces:**
- Consumes: VoxelGrid (Task 1)
- Produces:
  - `VoxelMesher.build(g: VoxelGrid, color: Color, voxel: float) -> ArrayMesh`
    - One surface of triangles, with vertex colours and normals.
    - Mesh-local space: the grid is centred on the origin, so cell c's min corner is at `(Vector3(c) - Vector3(g.size)/2.0) * voxel`.
    - It emits only faces whose neighbour is empty.
    - Skin faces get `color` times a brightness from 0.85 to 1.0, hashed from `offset + c` so pieces keep their shading. Cut faces get `color.darkened(0.45)`.
    - An empty grid returns an ArrayMesh with no surfaces.
  - `VoxelMesher.face_count(mesh: ArrayMesh) -> int`: the vertex count / 6 (two triangles per face, 6 vertices)
  - `class_name Wound`:
    - `enum Kind { KNIFE, SWORD, CLAW, BITE, ARROW, BLUNT }`
    - `const SHAPES`: the Global Constraints table
    - `static func cells(kind: int, hit: Vector3i, dir: Vector3, size: Vector3i) -> Array`
    - `dir` is in grid space. The depth axis is the dominant axis of `dir`, and cells go from `hit` inward along its sign.
    - The slash axis is the remaining axis that isn't Y, or X if depth is along Y. Slashes are centred on `hit`.
    - CLAW lines are offset along Y by −2, 0 and +2 (along Z if depth is Y).
    - Holes are centred on `hit`; BITE spans `hit` and `hit + 1` on the two cross axes.
    - BLUNT is all cells within radius 2 on the cross plane, depth 1.
    - Cells outside `size` are dropped.

- [ ] **Step 1: Write the failing tests**:
  - `test_cube_has_24_faces`: a full 2×2×2 grid gives 24 faces
  - `test_carved_corner_faces`: carving (0,0,0) of 2×2×2 still gives 24 faces (3 removed skin faces, 3 new cut faces)
  - `test_cut_faces_are_dark`: after carving a 3×3×3 centre-face cell, some vertex colour equals `color.darkened(0.45)`
  - `test_empty_grid_mesh`: no surfaces
  - `test_knife_cells`: KNIFE at hit (0,7,2) dir (1,0,0) on 5×16×5 gives exactly 10 cells: x 0..1 × z 0..4 at y 7
  - `test_claw_three_lines`: the CLAW cells have y values {5,7,9}
  - `test_arrow_depth`: ARROW gives 5 cells in a line
  - `test_cells_clipped`: SWORD at the edge of a 4×14×4 grid returns no out-of-bounds cells

- [ ] **Step 2: Run** `./run_tests.sh test_voxel_mesher` and `./run_tests.sh test_wound`. Expected: FAIL.
- [ ] **Step 3: Implement** both files.
- [ ] **Step 4: Run** both. Expected: PASS.
- [ ] **Step 5: Commit** `feat: voxel mesher and wound shapes`

### Task 3: LimbBody without limb health

**Files:**
- Modify: `scripts/body/limb_body.gd`, `scripts/items/hands.gd`
- Test: `tests/test_limb_body.gd` (rewrite the health tests), `tests/test_hands.gd`

**Interfaces:**
- Produces, in `LimbBody`:
  - `const VITAL_HP := {"head": 30.0, "torso": 100.0}`. `MAX_HP` is removed.
  - `enum State { PRESENT, STUMP, GONE }`
  - `state(l) -> int`
  - `has_limb(l)`:
    - arms and legs: `state == PRESENT`
    - head and torso: alive and hp > 0
  - `is_attached(l) -> bool`: `state != GONE`
  - `hp(l)`: only the head and torso have health
  - `damage(l, amount)`: ignored for arms and legs, and when dead
  - `disable_limb(l) -> bool`: PRESENT → STUMP, emits `limb_disabled(l)`
  - `remove_limb(l) -> bool`:
    - For an arm or leg in any attached state: → GONE. Emits `limb_disabled` if it was PRESENT, then `limb_lost`.
    - For the head or torso: kills, as today.
  - `reset()`: everything PRESENT, with vital HP full
- `Hands` connects `limb_disabled` (instead of `limb_lost`) to its drop check.

- [ ] **Step 1: Update the tests:**
  - Delete `test_damage_removes_limb_at_zero`.
  - Add `test_limb_damage_ignored`: `damage("leg_l", 999)` leaves `has_limb("leg_l")` true
  - Add `test_disable_makes_stump`: `disable_limb("leg_l")` gives state STUMP, `has_limb` false, `is_attached` true, mode HOP, and one `limb_disabled` emission
  - Add `test_remove_stump_emits_lost_only`
  - Adapt the reset test to `VITAL_HP`
  - In `test_hands`, add `test_stump_arm_drops_bow`: `disable_limb("arm_l")` while holding the bow drops it
- [ ] **Step 2: Run** `./run_tests.sh test_limb_body` and `./run_tests.sh test_hands`. Expected: the new tests FAIL.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run** both. Expected: PASS. Run the full suite and note which other tests break. They are expected to be in combat, creature and player, and get fixed in Tasks 5–6.
- [ ] **Step 5: Commit** `feat: limbs have no health; stump state`

### Task 4: VoxelPart and voxel rig

**Files:**
- Create: `scripts/body/voxel_part.gd`
- Modify: `scripts/body/body_rig.gd`, `scripts/creature/creature.gd` (rounded proportions)
- Test: `tests/test_body_rig.gd`

**Interfaces:**
- Consumes: VoxelGrid, VoxelMesher, Wound, the LimbBody API
- Produces:
  - `class_name VoxelPart extends Node3D`, with children Mesh (MeshInstance3D) and Hitbox (Area3D on layer 8, with a box the size of the grid's bounds)
    - Fields: `grid`, `limb: String`, `color`, `owner_body: LimbBody`, `rig` (BodyRig or null), `debris: RigidBody3D` (null when live)
    - The Hitbox has metas `limb`, `owner_body`, `rig` and `voxel_part`
    - `setup(g, limb, color, owner_body, rig)`
    - `rebuild()`: rebuilds the mesh and resizes and recentres the hitbox to the grid's bounds
    - `ray_world(from: Vector3, to: Vector3) -> Dictionary`: `{position, normal, cell}` in world space, or `{}`
    - `carve_world(point: Vector3, dir: Vector3, kind: int) -> Array`
      - Converts to grid space, nudging half a voxel inward from `point`, so the cell found is the hit cell.
      - Carves `Wound.cells`, then `split_disconnected`, then `rebuild`.
      - Returns the split grids.
    - `piece_transform(piece: VoxelGrid) -> Transform3D`: the world transform for a piece's centre
  - In `BodyRig`:
    - `VOXEL := 0.05`
    - The player's leg is 0.25; the creature's proportions are rounded as in the spec
    - `part(l)` still returns the pivot
    - `voxel_part(l) -> VoxelPart`
    - `apply_wound(l, point, dir, kind) -> int`: returns the cells removed
      - Pieces are spawned through `spawn_piece`.
      - If the part's grid is empty: free the pivot and call `body.remove_limb(l)`.
      - Else, if `not grid.end_attached()`: `body.disable_limb(l)`.
      - Head anchor BOTTOM, arms and legs TOP, torso NONE.
    - `static spawn_piece(parent: Node, g: VoxelGrid, xform: Transform3D, limb, color, owner) -> RigidBody3D`
      - Skips pieces under 4 cells and returns null.
      - The piece goes in group "debris" with meta limb and owner.
      - It gets a box collider with the grid's bounds, and a VoxelPart with `debris` set.
    - `_to_rigid`, `detach` and `go_ragdoll` move the live VoxelPart's grid into the rigid body (keeping its anchor), not a BoxMesh.

- [ ] **Step 1: Write the failing tests** in `test_body_rig.gd`:
  - `test_parts_are_voxel`: the player rig's `voxel_part("arm_l").grid.count() == 224`
  - `test_three_knife_slashes_sever_leg`:
    - Make 3 `apply_wound("leg_r", <the leg's front surface centre at knee height>, <inward>, Wound.Kind.KNIFE)` calls.
    - Expect the state to be STUMP, `leg_count() == 1`, and exactly one new debris node with limb "leg_r".
  - `test_off_centre_cut_keeps_leg`: 3 knife slashes 2 voxels off centre leave the leg PRESENT
  - `test_cut_at_hip_removes_leg`: carving all layers from y=13 upward with sword hits gives state GONE
  - `test_neck_cut_kills`: sword slashes at the head's bottom layer until `alive` is false
  - The existing collapse and ragdoll tests stay, and must still pass with voxel meshes.
- [ ] **Step 2: Run** `./run_tests.sh test_body_rig`. Expected: FAIL.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run** `./run_tests.sh test_body_rig`. Expected: PASS.
- [ ] **Step 5: Commit** `feat: voxel body parts that carve and sever`

### Task 5: Voxel-accurate attacks

**Files:**
- Modify: `scripts/combat/attack.gd`, `scripts/combat/arrow.gd`, `scripts/creature/creature.gd`, `scripts/player/player.gd`
- Test: `tests/test_combat.gd`, `tests/test_creature.gd`, `tests/test_player.gd`

**Interfaces:**
- `Attack.ray_limb(from, origin, to, exclude, hit_out := {}) -> String`
  - On a hitbox with `voxel_part`, it calls `ray_world`. On a miss, it adds that RID to the exclusion list and continues.
  - `hit_out` gets `position` (the voxel surface), `normal`, `collider` and `part`.
  - It returns the limb, or "" for walls and misses.
- `Attack.apply_hit(hit: Dictionary, dir: Vector3, kind: int, vital_damage: float) -> void`
  - Live body (rig valid and owner alive): `rig.apply_wound`, plus `owner_body.damage(limb, vital_damage)` for the head and torso.
  - Otherwise: `BodyRig.carve_debris(part, point, dir, kind)` (Task 6). Until Task 6, this is a no-op stub.
- `Attack.melee(from, origin, dir, reach, kind, vital_damage, exclude) -> String`
- Arrow: `Wound.Kind.ARROW`, vital damage 35. It sticks into the hit VoxelPart.
- Creature: CLAW, 15 vital; BITE, 7.5 vital when it has no arms.
- Player attack table: stick BLUNT 25, fist BLUNT 10, headbutt BLUNT 8. Knife and sword come in Task 7.

- [ ] **Step 1: Update and add tests:**
  - Rewrite the HP-based asserts in `test_combat`, `test_creature` and `test_player` as voxel counts (for example, a punch lowers the target torso's `grid.count()` and its torso hp by 10).
  - `test_arrow_through_claw_hole`:
    - Carve a 1-voxel tunnel through the target's arm with ARROW, then fire an arrow along the tunnel.
    - The arrow must not stick in that arm; it hits the torso behind it.
  - `test_creature_claw_carves_player`: one strike lowers some player part's count
  - Replace the old arrow-severs test with "an arrow that empties a part drops to the floor".
- [ ] **Step 2: Run** `./run_tests.sh test_combat`. Expected: FAIL.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run the full suite.** Expected: PASS.
- [ ] **Step 5: Commit** `feat: voxel-accurate hits and shaped wounds`

### Task 6: Carvable dead bodies and pieces

**Files:**
- Modify: `scripts/body/body_rig.gd`, `scripts/combat/attack.gd`
- Test: `tests/test_body_rig.gd`

**Interfaces:**
- `static BodyRig.carve_debris(part: VoxelPart, point, dir, kind) -> void`
  - Carves, then spawns the split grids as new pieces placed by `piece_transform`, with the debris body's velocity.
  - If the part's grid has fewer than 4 cells left, the debris body is freed.
  - Otherwise its box collider is resized and recentred to the grid bounds.
  - It never touches `owner_body`.

- [ ] **Step 1: Write the failing tests:**
  - `test_severed_leg_can_be_cut`:
    - Debug-remove `leg_l`, let it fall for 30 frames, then sword it twice through its middle with `Attack.melee` from above.
    - Expect the debris count with limb "leg_l" to be at least 2.
  - `test_ragdoll_forearm_drops`:
    - Kill, let it settle for 30 frames, then cut the ragdoll `arm_l` 3 layers above its end with SWORD slashes.
    - A new piece appears, and the joint-held arm piece keeps the top part.
  - `test_dead_hit_keeps_state`: hitting a corpse's torso leaves `alive == false` and torso hp unchanged, with no errors
  - `test_tiny_piece_removed`: carving a piece down below 4 cells frees it
- [ ] **Step 2: Run** `./run_tests.sh test_body_rig`. Expected: FAIL.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run the full suite.** Expected: PASS.
- [ ] **Step 5: Commit** `feat: dead bodies and severed pieces stay carvable`

### Task 7: Knife and sword

**Files:**
- Modify: `scripts/items/item_data.gd`, `scripts/items/pickup.gd`, `scripts/player/player.gd`, `scripts/main.gd`
- Test: `tests/test_player.gd`

**Interfaces:**
- `ItemData.knife()` and `ItemData.sword()`, both one-handed
- Pickup visuals and colliders:
  - knife: 0.3 m, a grey blade and a dark handle
  - sword: 0.9 m, a grey blade, a crossguard and a handle
  - Both lie along Z, like the stick.
- `main.ITEM_STARTS` adds knife (0, 0.3, 2) and sword (4, 0.3, 1). R returns them.
- Player attacks: knife reach 1.8, cooldown 0.35, KNIFE, vital 15; sword reach 2.4, cooldown 0.6, SWORD, vital 30.

- [ ] **Step 1: Write the failing tests:**
  - `test_knife_and_sword_in_level`: `find_pickup("knife")` and `find_pickup("sword")` are not null
  - `test_reset_returns_blades`
  - `test_sword_cuts_creature_leg`: with the sword held, attacking the creature's leg twice at the same height leaves it a stump
- [ ] **Step 2: Run** `./run_tests.sh test_player`. Expected: FAIL.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run the full suite.** Expected: PASS.
- [ ] **Step 5: Commit** `feat: knife and sword`

### Task 8: HUD states, speed limit, publish

**Files:**
- Modify: `scripts/ui/hud.gd`
- Create: `tests/test_perf.gd`
- Test: `tests/test_room.gd` (HUD)

**Interfaces:**
- HUD colours:
  - whole: (0.85, 0.85, 0.85)
  - wounded: blends towards (0.9, 0.6, 0.6) by the fraction of cells lost
  - stump: orange (1.0, 0.55, 0.1)
  - gone: red (0.8, 0.1, 0.1, 0.6)
- `Hud.limb_color(l) -> Color` is exposed for tests.

- [ ] **Step 1: Write the failing tests:**
  - `test_hud_stump_orange`: after `disable_limb("leg_l")`, `limb_color("leg_l")` is orange
  - `test_carve_rebuild_under_2ms`:
    - Run 50 KNIFE carve-and-rebuild calls on fresh 12×14×7 torso VoxelParts.
    - The average wall time must be under 2.0 ms, measured with `Time.get_ticks_usec`.
- [ ] **Step 2: Run** `./run_tests.sh test_room` and `./run_tests.sh test_perf`. Expected: the HUD test FAILs; the perf test PASSes or FAILs (a pass is acceptable here as a limit, not a feature).
- [ ] **Step 3: Implement** the HUD colours.
- [ ] **Step 4: Check the build:**
  - Run the full suite. Expected: PASS.
  - Run the 18-creature stress profile again. Expected: logic plus physics under 4 ms.
  - Run `tools/export_web.sh`. Expected: it completes.
- [ ] **Step 5: Commit** `feat: HUD limb states and speed limit test`. Push to origin main and republish the web artifact.
