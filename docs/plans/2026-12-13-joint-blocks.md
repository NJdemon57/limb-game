# Joint blocks plan

Spec: `docs/specs/2026-12-13-joint-blocks-design.md`. All in `scripts/body/body_rig.gd`
(+ `VoxelPart.carve_near`), tests in `tests/test_joint_blocks.gd`.

1. Build: 8 blocks with names, sizes, segment "joint", hidden inside straight limbs,
   98 % mesh. Tests first.
2. Pose: holders turn by half the joint rotation; a bent elbow/knee block covers the outer
   corner of the gap.
3. `VoxelPart.carve_near(point, dir, kind)`: carves only overlapping cells, never a cell
   far from the hit.
4. Wounds both ways in `apply_wound_part` (segment → blocks, block → segments,
   torso → hips); severing/stump rules unchanged; blocks go with dropped pieces.
5. Ragdoll/detach/debris: blocks move into the right bodies; `carve_debris` carves
   siblings in the same body; react() and wholeness() include blocks.
6. Update the existing tests whose piece counts change; full suite, commit, push, web
   build, publish, CLAUDE.md.
