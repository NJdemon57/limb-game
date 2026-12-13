# Plan: voxel sewer map

1. Tests first (`tests/test_sewer.gd`): grid solid in walls and vault, empty in doorways and tunnel
   air, every snapped collider centre is solid, voxel mesh vertices lie on the 10 cm grid,
   build-time budget.
2. `VoxelWorld` (run-length grid) with add_run (overwrite), get_cell, is_solid.
3. `LevelKit` rasterises: snapped boxes, generic shapes (inside test), prisms; merges runs into boxes;
   writes the grid; keeps decals off-grid.
4. `SewerBuilder`: vault, pipe and arched walls as prisms; no facets; drop kerbs; bars every 20 cm.
5. Shaders: per-cube tint and edges; wetness/puddles per cube; bricks 3×1 voxels; tiles 2 or 4 voxels.
6. Measure build time headless and in the browser; screenshot the same teleport points.
7. Full suite, commit, rebase, push, export, publish to the sewer artifact.
