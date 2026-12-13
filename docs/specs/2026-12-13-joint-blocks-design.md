# Joint blocks (design)

**Why:** bent elbows, knees, shoulders and hips open a wedge-shaped gap between the two
boxes, so limbs look detached. The user asked for joints that look connected and that take
damage like the rest of the body. A save of the game before this change is on the
`backup/before-joint-blocks` branch, in case we switch to bending meshes later.

## Approaches

- **A, joint blocks (chosen):** a small voxel cube at each joint pivot, turned half the
  joint's angle, so it fills the outer wedge when the joint bends. The cubes stay cubes,
  hits land where they look, and cutting, severing and ragdolls keep working.
- B, bending (skinned) meshes: one grid per limb whose surface bends at the joint. Smooth,
  but voxels stretch near the joint, hits there are only approximate, and it rewrites
  limb building, wounds, severing and ragdolls. Kept as the fallback if A looks wrong.

## Design

- 8 blocks per full body: `shoulder_l/r`, `elbow_l/r`, `hip_l/r`, `knee_l/r`
  (`BodyRig.joint_block(name)`). Each is its own `VoxelPart` with `segment = "joint"`,
  `limb` = the arm/leg, anchor NONE (a cut keeps the largest piece).
- Size: the limb's width (arm 4×4×4 voxels, leg 5×5×5).
- Placement: elbows/knees sit on the elbow/knee pivot (inside the lower segment's node);
  shoulders/hips on the limb pivot. Its holder node turns by half of its parent's pose
  rotation the other way, so in the world it sits halfway between the two pieces.
- Shoulders are offset so their top is flush with the top of the upper arm (they would
  otherwise poke 1 voxel above it). Hips sit on the pivot: their top half hides in the torso.
- Straight limbs: the block is fully inside the neighbouring boxes; its mesh is drawn at
  98 % size so its faces never flicker against theirs.
- **Damage:** a hit on a segment also carves the joint blocks next to it, with the same
  wound in the same world place (only the cells that overlap). A hit on a block also carves
  the segments next to it, and their rules decide stumps and severing as before. Torso
  hits also carve the hip blocks (not the other way round: leg hits never hurt the torso).
- A lost forearm/shin takes its elbow/knee block with it; a severed limb takes its shoulder/
  hip block. In the ragdoll each block rides in its segment's body; carving a ragdoll or
  loose piece also carves the other voxel parts in the same body.
- Hit reactions: a block hit flinches like a hit on the lower segment (elbow/knee) or the
  upper one (shoulder/hip).
