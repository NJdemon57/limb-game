# T-shaped torso (design)

**Why:** arms sat 2 cm beside a box torso and looked unattached. The user drew a T: a shoulder
bar the arms hang from, with corners trimmed. If it still doesn't convince, the next step is
bending limbs, keeping this T torso.

- Torso grid = body width + one arm width on each side. The top `SHOULDER_ROWS` (2) rows are
  full width (the shoulders); below them the body is only between the arms.
- Rounded: every cell lying on two of the box's outer faces is removed (bevelled edges and
  corners), except under the shoulders, where the arms sit.
- `VoxelGrid.trim()` removes cells from the part's *shape* (kept in `shape`, shared with cut
  pieces), so the mesher draws those faces as skin, not as wounds.
- Arms hang flush: top against the shoulder's underside, inner side against the body; the
  shoulder pivot is at the arm's top (upper arm 5 cm longer to the elbow than before, same
  total arm length, so hands hang at mid-thigh and the aiming reach stays the same).
- Shoulder joint blocks sit on the pivot, one voxel lower, half in the shoulder, half in the arm.
- The shoulders are torso: hits there carve the torso and do torso damage.
- The torso's hitbox and ragdoll colliders are two boxes (body + shoulder bar), so arms and
  dead forearms never sit inside the torso's collider.
