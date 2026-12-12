# Voxel Bodies — Design

Date: 2026-12-12 · Status: approved by the user (with sword and damageable dead bodies added)

## Intent

Every body part of the player and the creature becomes a grid of small cubes (voxels) instead of one solid box. Hits carve voxels out where they land. A limb comes off at the point where the cut goes all the way through, because nothing holds it on anymore. This is the base for the next feature, bleeding: wounds will be where blood comes from.

The goal is surprising, physical moments: a leg hanging by a few cubes, an arm cut off below the elbow mid-fight, an arrow passing through a hole that a claw already made.

## Decisions made by the user

- **Approach B:** missing voxels are real damage. A limb is severed at the point where every voxel connecting it to the body is gone.
- **No limb health.** Arms and legs have no HP. Only the voxels decide whether they come off.
- **A limb works only while its end is attached.** If the hand or foot is cut off, the limb loses its function: a leg without a foot counts as a lost leg for movement (hopping), and an arm without a hand can't hold or use items. The stump stays on the body.
- **Both the player and the creature** use the same voxel bodies.
- **No bleeding effect yet.**
- **A sword and a knife** lie in the room as items.
- **Dead bodies stay damageable:** ragdolls of dead players and creatures, and severed pieces on the floor, can still be hit, carved and cut into smaller pieces.

## Goals

1. Each body part is a voxel grid with the same outer size and look as today's boxes.
2. Hits from each weapon carve a wound of a different shape at the exact hit point.
3. After each carve, any part no longer connected to the body falls off as a physics piece showing the same voxels.
4. A limb whose end (hand or foot) is disconnected loses its function; movement, items and the HUD follow this.
5. Hits are voxel-accurate: a ray or arrow passes through holes and hits the first real voxel behind them.
6. The death ragdoll and severed pieces keep their carved shape.
7. R (reset) restores full bodies.
8. Dead bodies (ragdoll parts) and severed pieces keep their grids and hitboxes and can still be carved and split.
9. It stays fast: a hit (carve + connectivity + mesh rebuild) costs under 2 ms on this machine, and drawing a body costs about the same as today.

## Non-goals (this step)

- Bleeding, blood particles, blood loss as a death cause.
- Loading the user's own voxel model files (.vox). The grid format is chosen so this can be added later.
- Splitting the torso in two. Torso voxels can be carved, and chips that come loose fall off, but the torso stays the body's core.
- Arms or legs falling off because the torso around their shoulder or hip was carved away. Arms, legs and head attach to their pivot, not to torso voxels.
- Multiplayer.

## Anti-goals

- Severing that feels random: a limb must never come off unless a visible cut went through it.
- Frame drops on hit.

## Approaches considered

| | Approach | Trade-off |
|---|---|---|
| **A (chosen)** | One voxel grid per body part, drawn as one generated mesh containing only exposed faces, rebuilt when that part is hit. The box hitbox remains as a fast first test; a voxel walk through the grid finds the exact voxel. | A little more code (mesh building, voxel ray walk). Cost scales with the visible surface, not the volume. Ready for .vox models later. |
| B | Draw every voxel as a separate instance (MultiMesh) and hide hit voxels. | Simplest to write, but every interior voxel is drawn too: about 3,000 cubes per body, and 10 creatures would mean tens of thousands. |
| C | Each voxel is its own physics body. | Far too expensive; never a real option. |

Approach A was chosen because the user handed over the how, and it is the only option that stays fast with many creatures.

## Design

### Voxel size and shapes

- **Voxel size:** 0.05 m (5 cm). An arm is 4×14×4 voxels, and a full body is about 2,800 voxels.
- **Part sizes:** rounded to multiples of 5 cm. The player's leg goes from 0.24 to 0.25 m; the creature's 0.42×0.34×0.52 head becomes 0.40×0.35×0.50, and so on. The look stays the same.

### VoxelGrid (new, `scripts/body/voxel_grid.gd`)

A plain data class holding the grid size and one byte per cell (solid or empty). Operations:

- **Anchor layer:** the face where the part attaches. Arms and legs attach at the top layer, the head at the bottom layer (the neck). The torso has no anchor: its largest connected piece stays.
- **End region:** the bottom 3 layers of an arm or leg (the hand or foot).
- **`carve(cells)`:** removes cells and returns how many were removed.
- **`split_disconnected()`:** flood-fills from the anchor and removes every solid cell it doesn't reach, returning those cells as one or more new grids (each with its offset).
- **`end_attached()`:** true while at least one end-region voxel is still connected to the anchor.
- **`raycast(origin, dir)`:** a voxel walk that returns the first solid cell and its entry face.

### Mesh

A **voxel mesher** (`scripts/body/voxel_mesher.gd`) builds an ArrayMesh from a grid, emitting only faces whose neighbour cell is empty.

- **Shading:** each voxel gets a small random brightness change, so the per-voxel look survives without the old texture trick.
- **Cut faces:** faces exposed by carving (faces that were interior in the original full grid) are drawn in a darker shade of the body's colour, so wounds are readable. Red and blood are left for the bleeding step.

### Wounds (new, `scripts/combat/wound.gd`)

A wound shape is defined in voxel units relative to the hit point and the attack direction. Each slash is horizontal: it lies perpendicular to the attack direction, so a slash across an arm or leg cuts across it.

| Weapon | Shape | Depth (voxels) | Hits to sever a player leg (5×5) |
|---|---|---|---|
| Knife (new item) | 1 slash, 5 long, 1 wide | 2 | ≈3 |
| Sword (new item) | 1 slash, 9 long, 1 wide | 3 | ≈2 |
| Creature claw | 3 parallel slashes, 2 apart, 4 long | 2 | ≈3 |
| Creature bite (no arms) | small 2×2 hole | 2 | more |
| Arrow | 1×1 hole | 5 (goes through an arm) | many (holes, rarely severs) |
| Stick, fist, headbutt | blunt dent, radius 2 | 1 | many |

Depth and length are the main balance settings and live together in one table in `wound.gd`. Severing a leg in about 3 knife or claw hits matches today's pace, where 3 creature hits took a leg.

### Hit detection

`Attack.ray_limb` keeps the box hitboxes as a quick first test. When the ray hits a box, it is walked through that part's grid. If it meets a solid voxel, that voxel's world position is the hit point. If it doesn't (it went through a hole), the ray continues past the box. The arrow uses the same function, so arrows fly through holes.

`Attack.melee(from, origin, dir, reach, wound, vital_damage, exclude)` carves the wound. If the part is the head or torso, it also applies `vital_damage` to that part's health.

### Body state (`LimbBody` changes)

- **Health:** arm and leg health is removed. The head (30) and torso (100) keep health, and death works as today.
- **Limb states:** arms and legs are either present, stump or gone.
  - present: has its end, functional
  - stump: attached but has lost its end, not functional
  - gone: nothing left attached
- **`has_limb(l)`:** means functional, so movement modes, `arm_count` and `leg_count`, item holding and auto-drop all keep working with no changes to their callers.
- **New `limb_disabled(l)` signal**, sent when a limb stops being functional. `limb_lost` keeps its meaning of "fully gone".
- **The head:** if the neck is cut through, the head falls off and the body dies.

### Rig (`BodyRig` changes)

- **Build:** each part gets a grid, a mesh built from it, and a box hitbox of the original size.
- **`apply_wound(limb, hit_point, dir, wound)`:** carves, splits off disconnected pieces as physics debris (the same voxel mesh, with a box collider sized to the piece's bounds), rebuilds the part's mesh, and reports to `LimbBody`, which disables the limb or removes it if nothing is left.
- **Existing paths:** debug keys 1–5 and `detach` cut a part off entirely, as today. The death ragdoll uses each part's current carved mesh.
- **Reset:** rebuilds full grids.

### HUD

The limb panel shows each part as one of:
- whole (light)
- wounded, with a colour based on how many voxels remain
- stump (orange)
- gone (red)

### New items: knife and sword

- **Knife:** one-handed, 0.3 m, reach 1.8 m, cooldown 0.35 s, knife wound.
- **Sword:** one-handed, 0.9 m, reach 2.4 m, cooldown 0.6 s, sword wound.

Both lie in the room as pickups and return to their start spots on R.

### Dead bodies and severed pieces

Every piece of debris (a severed limb, a carved-off chunk, a ragdoll part) is a RigidBody3D that keeps its VoxelGrid, its mesh and a box hitbox on the hitbox layer. The hitbox carries the same metadata as a live one, plus a link to its debris body.

- **Carving:** `Attack.ray_limb` and arrows hit debris hitboxes exactly like live ones. Carving a debris piece runs the same carve and split.
- **Ragdoll parts held by a joint:** the anchor is the joint side, so a dead arm cut at the elbow drops its forearm and keeps the upper arm on the body.
- **Loose pieces:** the largest connected piece keeps the original body and the rest become new pieces.
- **Clean-up:** pieces with fewer than 4 voxels are deleted instead of spawned, to avoid dust.
- **Damage limits:** hitting a dead body applies no health damage and never changes the dead body's state.

### Performance

- **Hit cost:** a hit rebuilds one part's mesh (at most 1,200 voxels) and floods one grid.
- **Speed limit test:** a test fails if carving and rebuilding a torso takes over 2 ms on average.
- **Stress test:** the earlier 18-creature stress run is repeated with carved bodies.

### Tests

New tests:
- grid carving, split and end-attached logic
- mesher face counts (a full 2×2×2 grid gives 24 faces; one carved corner changes it predictably)
- voxel ray hits and passing through holes
- each wound shape's cells
- "3 knife slashes across a player leg sever it"
- "cutting off the foot leaves a stump and the player hops"
- "an arrow through a claw hole passes through"
- "a severed leg on the floor can be cut in two"
- "a ragdoll arm cut at the elbow drops its forearm"
- the speed limit

Existing tests that use limb health (`test_limb_body`, `test_combat`, `test_creature`, `test_player`) are updated to the new rules.

## Left to the builder

- Exact random-brightness range.
- Debris collider details (a box sized to the piece's bounds is enough).
- How the HUD's wounded colours are blended.
