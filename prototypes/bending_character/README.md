# Bending character test

A throwaway test, separate from the game (`prototypes/.gdignore` keeps the game from loading
it). Our character with the game's T torso, but each arm and leg is one voxel mesh skinned to
a skeleton, so it bends at the elbow/knee instead of hinging, and the top of each limb stays
fixed to the torso. No cutting yet: this only shows the look.

- `bend_body.gd` builds the skeleton, the skinned meshes and the bone weights.
- `main.gd` is the viewer: pose loops, sliders, bend softness, orbit camera.
- `./export_web.sh` builds it to `build/bending/` (git-ignored).
