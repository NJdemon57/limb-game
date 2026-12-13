# Sewer map (atmosphere test) — design

Goal: a hand-designed, medium-size level to test the game's atmosphere. No creatures, no player
body: a walking camera only. A sewer is the hidden access route to a secret underground facility;
its walls have doorways (no doors yet) that lead to rooms and to abandoned labs.

It lives beside the test level and doesn't change it: own scene, own scripts, own web build.

## Layout (top view, metres; x → east, z ↓ south; walkway level y = 0, street y = 6)

```
                                    z=-34  rubble (collapsed tunnel)
                                      │B│
                           [closet]═══│B│        ┌──── Lab 1 (chemistry) ────┐
                                      │B│        └────────┬──────────────────┘
                                      │B│═══ corridor ════╧═══════════╤═══╡  Lab 3       │
                                      │B│  (checkpoint desk)  ┌─Lab 2─┴┐ [storage] (specimen tanks)
                                      │B│                     └────────┘ 
             [maintenance]          ┌─┴─┴─┐
                  ║                 │  J  │  junction chamber: water basin, pillars, 6 m ceiling
 outflow ▒════A═══════A═══════A═════│     │
 grate        ║       ║             └─────┘
         [shaft room] [closet]
              ▲ ladder up to the street (manhole)
```

- **Street** (y = 6): a short dark back alley between two building walls with fences at the
  ends, a sodium street lamp, a dumpster and the open manhole with its cover beside it. Spawn here.
- **Shaft**: 1 × 1 m brick shaft from the street down to a small shaft room off tunnel A.
  A ladder on its wall: stand at it and hold W to climb, S to go down. Dropping down also works.
- **Tunnel A** (x −7 … 39, along x) and **Tunnel B** (z −6 … −34, along −z): brick vault like
  the reference photo. A dirty water channel in the middle (1.6 m wide, 0.6 m deep, water at
  −0.35), raised walkways on both sides, a pipe on brackets along one wall, a few weak warm
  lamps (some dead, one flickering). Grated footbridges cross the channel. The channel can be
  stepped into (jump to get out).
- **Junction J** (x 39 … 51, z −6 … 6): both channels pour into a square basin; walkways around it,
  pillars, a higher flat ceiling.
- **Facility** (behind a doorway in tunnel B's east wall at z −18): concrete service corridor with a
  checkpoint desk, then tiled corridor, flickering fluorescent panels, red emergency lights.
  Lab 1 (benches, cabinets, papers, overturned stools), Lab 2 (computers, desks), storage, Lab 3
  (cracked specimen tanks with green glow, operating table, cages).
- Doorways are 1.2 × 2.1 m gaps with lintels, no doors.

## Camera (`WalkCam`)
CharacterBody3D capsule, eye at 1.6 m. WASD, Shift run (7 m/s; walk 5), C crouch, Space jump,
mouse look (click to capture, Esc to release), F flashlight, N noclip fly, 1–8 teleport to points
of interest (street, shaft, tunnel A, junction, facility door, corridor, lab 1, lab 3).
Small FPS label + key hint.

## Rendering (gl_compatibility / web)
- Geometry is merged into one mesh per material per chunk (~4 m tunnel segment or one room):
  few draw calls, and the 8-lights-per-object limit counts per chunk.
- Procedural shaders, no textures: brick (world-space, darker/wetter near the floor, streaks),
  wet concrete (puddle gloss), lab tiles, murky flowing water.
- Darkness, depth fog, glow for emissive lamps. Only a few lights cast shadows; the flashlight does.

## Build & publish
`scenes/sewer.tscn` is picked as main scene by the custom export feature `sewer`
(preset "Web Sewer", `tools/export_sewer_web.sh` → `build/web_sewer`), published to its own artifact
so the test-level build stays untouched.

## Not now
Doors, creatures, loot, sound (procedural water/drips is the next atmosphere step).

## Voxel version (decided 2026-12-13)

The whole map is built from 10 cm voxels, stored as a real grid so walls can become breakable
later. Same layout, rooms and lights.

- **Grid**: `VoxelWorld`, run-length rows along x (key (y, z) → runs [x0, x1, material id]).
  Cell i spans [i·0.1, (i+1)·0.1). Coordinates convert with `roundi(v * 10)`, never `floor(v / 0.1)`.
- **Rasterising**: every piece the builder adds becomes cells. Axis-aligned boxes snap to the grid;
  anything thinner than one voxel becomes one voxel thick. Rotated boxes, cylinders, spheres and
  tires are filled cell by cell (a cell is solid if its centre is inside). The vault, the pipes and
  the junction's arched walls are prisms tested in 2D cross-section, so the arch is a stepped curve.
  Only paper-thin decals (papers, stains) and very thin wires stay smooth, off-grid.
- **Mesh**: the solid runs of each piece are merged into boxes (greedy along y, then z) and drawn
  as one merged mesh per material per chunk, as before. The shaders draw each 10 cm cube: per-cube
  tint, darker cube edges, and wetness/slime/puddles decided per cube.
- **Not grid**: water planes, glass (transparent), Label3D signs, papers.
- **Collision**: still box colliders (snapped to the grid). Breakable walls later need chunk meshes
  and collision rebuilt from the grid.
