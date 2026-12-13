# Limb — notes for Claude

An original co-op horror looting game in Godot 4 (in the genre of Lethal Company, but our own
game). Friends loot creature-filled facilities. Players and creatures have voxel bodies that
get carved by wounds and lose limbs where cuts go through (like Clone Drone). Claude writes
the code and helps the user learn Godot.

## How to work with the user

- The user writes in Turkish. **Always reply in English.**
- They care about results, not process details. Approvals are short ("lesgo", "tamam", "a yap").
- **"lesgo" means go: make the plan and start implementing without waiting for any further
  approval** (standing instruction from the user).
- If a message looks cut off mid-sentence, ask them to finish it.
- Process: brainstorm (short), design doc in `docs/specs/`, plan in `docs/plans/` for bigger
  work, then TDD (failing test first, then code). Small, clear changes can skip straight to TDD.
- When a choice is theirs to make, ask one clear question with your recommendation.
- **After every finished piece of work: run the full suite, commit, push to GitHub
  (`git push origin main`), rebuild the web version and publish it** (see below). GitHub is
  "our save tool".
- Do not spawn subagents unless the user asks.
- Commits end with the session's attribution lines. Never put model names in commits.
  Keep the user's email private.

## Game rules (decided)

- **Ragdoll only when dead.** While alive, bodies move with procedural animation.
- Arms and legs have no health: voxels decide. A limb works until its hand/foot end is cut off
  or it is cut through above the elbow/knee (then it's a stump); empty = gone.
  Only head and torso have health (player 30/100, creature 90/300); either reaching 0 kills.
- Each arm/leg is two voxel segments (upper + lower) joined at an elbow/knee.
- The torso is a T (`BodyRig._shape_torso`): a 2-voxel shoulder bar the arms hang from
  (flush, no gap), outer edges bevelled. Trimmed cells are part of the grid's `shape`, so they
  draw as skin; carved cells draw as wounds. Torso colliders are two boxes (body + bar).
  If the user doesn't like it, the next step is bending limbs, keeping the T torso.
- Joint blocks: a voxel cube (limb-wide) at each shoulder, elbow, hip and knee
  (`BodyRig.joint_block()`), turned half the joint's angle so bent limbs look connected;
  hidden inside straight limbs. Wounds spill between a block and the segments it joins
  (and torso -> hips, never legs -> torso); a dropped forearm/shin or severed limb takes its
  blocks; ragdoll cuts carve the other parts in the same body. Blocks add no mass.
- Dead bodies and loose pieces stay cuttable.
- Movement depends on limbs left: walk (2 legs), hop (1 leg, costs stamina), crawl (arms
  only), wriggle (none). Walk 5 m/s, run (Shift) 7 m/s, crouch (C) 2.5 m/s.
- Small ledges up to 0.35 m are stepped up automatically (0.15 m crawling); only level
  geometry, never loose parts or items.
- Weapons: fist, headbutt, stick, knife, sword, bow, automatic rifle (30 rounds, T reloads).
- **Guns are data.** `GunData` (`scripts/items/gun_data.gd`) holds a gun's numbers and its
  voxel-box model with marked points (muzzle, rear/front sight, grip). One `Gun` component
  (`scripts/combat/gun.gd`) fires, reloads, recoils, spreads, flashes and aims every gun.
  **To add a gun: add one entry in `GunData` (copy `rifle()`), give it an item spot in
  `main.gd` if it should lie in the level. No new gun code.** Bullets come from the camera
  through the crosshair; the flash shows at the model's muzzle. Hold RMB to aim down the sights:
  first person lines the notch and post up on screen centre (crosshair hidden, zoom, slower
  walk, less spread and recoil); third person goes over the shoulder. `BodyRig.reach()` puts the
  hand on the grip (two-bone reach, reusable for a two-handed hold).
- Melee swings are timed (`scripts/combat/swing.gd`): the blow lands at the strike moment, not
  on the click; slashes alternate sides. Hits make the struck part flinch from where it was hit
  (`HitReaction` springs in BodyRig), shove and briefly stagger the body (`Wound.FEEL` per weapon),
  and kick the player's camera. Dead bodies and loose pieces get a physical push.
- Keys: WASD, Shift run, Space jump, C crouch (Ctrl too in desktop builds; never Ctrl in the
  browser, Ctrl+W closes the tab), V first/third person, LMB attack, RMB aim (guns), E pick up,
  Q drop, T reload. Debug: 1–5 cut limbs, K die, R reset level.
- Not now: multiplayer, bleeding effects.

## Tools and commands

- Godot 4.8 at `/opt/godot/godot` (GDScript, gl_compatibility renderer, physics 60 Hz),
  with export templates in `~/.local/share/godot/export_templates/4.8.stable`.
  If missing in a new container, download `Godot_v4.8-stable_linux.x86_64.zip` and
  `Godot_v4.8-stable_export_templates.tpz` from github.com/godotengine/godot/releases.
- Tests: `./run_tests.sh [filter]` (filter = part of a test file name). Headless; engine
  errors fail tests. The full suite takes about 3 minutes; run it in the background or
  redirect the output to a file and read the tail.
- Web build: `tools/export_web.sh` → `build/web` (git-ignored). The .pck is shipped
  base64-encoded inside `index.pck.js`.
- Publish the playable build: the claude-artifacts `publish_files` tool with only
  `build/web/index.html` and `build/web/index.pck.js`, to the artifact with slug
  `4dd3a1fc-5d32-4169-80b7-da0d17b1bd2b` (get its current version with `get_artifact` first).
  Link: https://claude.ai/artifact/AcQHoz8NDauKvCvW7VyMZU
- **Sewer map** (atmosphere test, separate from the test level): `scenes/sewer.tscn`, picked as main
  scene by the export feature `sewer` (`run/main_scene.sewer` in project.godot, preset "Web Sewer").
  Build with `tools/export_sewer_web.sh` → `build/web_sewer`. Publish to its own artifact, slug
  `22bd070e-1184-463b-96cb-4b581293dc06` (https://claude.ai/artifact/5HoN6EPzLbvZcEVNwbEQ8D), with
  `publish_files` of only `index.html` and `index.pck.js` (the engine files are already there).
  Never publish the sewer to the test-level artifact or the other way round.
- Visual check: serve `build/web` with `python3 -m http.server 8765`, screenshot with
  Playwright Chromium launched with `--use-gl=angle --use-angle=swiftshader
  --enable-unsafe-swiftshader`. It runs at 1–7 fps, so you only get single frames.
  Stop the server afterwards.
- Physics layers: 1 world, 2 characters, 4 debris, 8 hitboxes. Voxel size 0.05 m.
- Bending-limbs test (separate from the game, `prototypes/bending_character/`, ignored by the
  game via `prototypes/.gdignore`): build with its `export_web.sh` → `build/bending/`, published
  as its own artifact, slug `bb758368-e0bc-44fe-80fc-75d64d9afcb9`
  (https://claude.ai/artifact/Q9bgbds3Me5BFthrohSHA8). A new artifact needs all 9 build files.

## Where things are

- `scripts/body/` — LimbBody (state), BodyRig (voxel parts, wounds, ragdoll), VoxelGrid,
  VoxelMesher, VoxelPart, ProceduralAnim, LimbMover (movement + step-up), Stamina.
- `scripts/combat/` — Attack (hit rays), Wound (cut shapes + hit feel), Arrow, Swing (melee
  timing), Gun (shared gun logic). `scripts/items/` — ItemData, GunData, Hands, Pickup (models).
- `scripts/player/player.gd`, `scripts/creature/creature.gd`, `scripts/items/`,
  `scripts/ui/hud.gd`, `scripts/world/room_builder.gd`, `scripts/main.gd` (test level).
- `scripts/world/` sewer map, **built from 10 cm voxels**: SewerBuilder (layout, rooms, props,
  lights), LevelKit (rasterises every piece into the grid — snapped boxes, shapes by inside test,
  prisms for the vault/pipes/arched walls — and draws it as merged grid-aligned boxes, one mesh per
  material per chunk, so the 8-lights-per-object limit counts per chunk; pieces under 2 cm stay
  smooth decals), VoxelWorld (the grid: run-length rows along x, `roundi(v * 10)` for boundaries;
  the level keeps it as meta "voxels"), SewerMaterials (shaders that draw the cubes: per-cube
  tint, cube edges, bricks 3x1 voxels), LightFlicker, WalkCam (body-less walking camera:
  F flashlight, N fly, 1–9 teleport, ladders), sewer_level.gd (prints the build time).
- `docs/specs/` designs, `docs/plans/` plans, `tests/` one file per area.

## Open items

- With 18 creatures, headless timing shows ~23 ms per frame of game logic (TIME_PROCESS).
  It was already there before the knees/elbows work and has not been investigated: find out
  if it is real before adding more creatures. Physics is ~5.4 ms.
- A severed leg cut again at the knee keeps its shin attached to the thigh piece.
- Colliders of carved parts keep their original box size.
- Debug keys 1–5 cut whole limbs off at the joint.
- Arrows stuck in a piece vanish when that piece is cut to dust.
- The rifle is held in one hand (no two-handed pose); `BodyRig.reach()` could place the other hand.
- While aiming in first person the muzzle flash hides behind the rear sight (only its light shows).
- Save before joint blocks: branch `backup/before-joint-blocks` (the user may switch to
  bending/skinned limbs from there if they don't like the blocks). GitHub refuses tag pushes
  from this environment; use branches as save points.
- Ragdoll cuts don't spill between separate bodies (an upper arm's cut never reaches the
  elbow block riding in the forearm's body). A cut right through a joint drops a chip of the
  block as its own piece.
- Sewer map: the mesh is drawn from each piece's merged runs, not re-meshed from the grid, and
  collision is still box colliders. Breakable walls will need chunk meshes and collision rebuilt
  from VoxelWorld. Build is ~0.3 s native, ~0.7 s in the browser (1.9 M voxels).
- The GitHub repository is public; the user hasn't said whether to make it private.

## Claude Code Game Studios (installed)

The Game Studios framework (github.com/Donchitos/Claude-Code-Game-Studios v1.3.0, MIT, see
`.claude/LICENSE-ccgs`) is installed: 49 agents in `.claude/agents/`, about 75 skills in
`.claude/skills/` (slash commands such as `/next-step`, `/adopt`, `/brainstorm`, `/quick-design`,
`/prototype`, `/playtest-report`, `/balance-check`, `/sprint-plan`, `/team-combat`, `/team-level`),
hooks in `.claude/hooks/` wired in `.claude/settings.json`, and settings in `project.yaml`
(engine set to Godot 4.8, code in `scripts/`, tests in `tests/`). Its own docs are under
`.claude/docs/` (start with `quick-start.md`) and `docs/WORKFLOW-GUIDE.md`; Godot API notes are in
`docs/engine-reference/godot/` (written for 4.7, the project runs 4.8). Game design documents go
in `design/gdd/` (rules in `design/CLAUDE.md`).

**This file's rules win over the framework's.** Its collaboration protocol (ask before every
write, no commits without instruction, approval per file) does not apply here: "lesgo" still
means go, finished work is still tested, committed, pushed to main and published, replies stay
in English, and subagents still need the user's request (the user running a skill that starts
agents, such as a `/team-*` skill, counts as asking). Framework skills that clash with ones
already in this environment: `/code-review`, `/brainstorm`, `/help`, `/settings`.
