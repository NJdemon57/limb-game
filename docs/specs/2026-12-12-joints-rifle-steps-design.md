# Knees & elbows, automatic rifle, tougher creature, small steps — design

**Why:** after trying first person, the user wants movement that looks natural, an automatic
weapon, a creature that doesn't die so fast, and no more jumping over tiny ledges (the
ramp's lip). All four go into the same build.

## 1. Knees and elbows (approach A, picked by the user)

**Goal:** limbs bend at the middle so walking, running, hopping, crawling and first-person
arms look natural. **Non-goal:** hands, feet or fingers as separate pieces.

**Approaches considered:** (A) split each arm/leg into two voxel segments with a joint —
picked; (B) only re-tune the current one-piece limb animation — smaller, but still stiff.

**Body**
- Each arm and leg becomes two voxel segments, half the limb's length each (rounded to whole
  voxels; the lower one gets the leftover): upper arm + forearm, thigh + shin.
- The lower segment hangs from a pivot at the end of the upper segment (elbow/knee), so
  bending the upper one carries the lower one.
- Gameplay still sees one limb (`arm_l`, `leg_r`, …): `LimbBody` is unchanged, the HUD
  figure is unchanged, both segments' hitboxes report the same limb name.

**Cutting** (the existing "cut through = it falls off" rules, applied per segment)
- Cut into the lower segment: loose bits fall as before. If the hand/foot end is cut off (or
  the whole lower segment is gone) the limb becomes a **stump** (stops working).
- Cut into the upper segment: loose bits fall. If the cut separates the elbow/knee end from
  the shoulder/hip, everything below falls **as one piece**: the cut-off part of the upper
  segment together with the whole lower segment, keeping the bend it had. The limb becomes a
  stump (something still hangs from the shoulder/hip) or is **gone** (nothing left).
- A limb cut off at the shoulder/hip falls as one piece with its lower segment attached.
- Dead bodies and loose pieces stay cuttable, as now.

**Death ragdoll:** each segment is its own physics piece, joined at the elbow/knee with a
hinge that only bends the natural way (knee back, elbow forward, about 0–140°).

**Animation** (procedural, as now; only while alive)
- Walk: thigh swings; the knee bends a lot while the leg swings forward and stays nearly
  straight while it carries the weight; a little bob and hip sway. Arms swing opposite the
  legs with elbows slightly bent, more on the forward swing.
- Run (Shift): longer, faster stride, deeper knee bend, more forward lean, elbows bent ~90°.
- Standing: knees soft, slow breathing, slight sway.
- Jump/fall: knees tucked, arms out.
- One-leg hop: the standing knee bends on landing and pushes off; the stump leg hangs.
- Crawl: arms pull with elbows bending; legs drag with knees bent. Wriggle unchanged in spirit.
- Creature uses the same animation with its hunch.
- First person: the shown arm is held like a real arm, upper arm down-forward and forearm
  pointing forward, hand at the lower right of the view; held items are in that hand.

## 2. Automatic rifle

- A rifle lies on the floor in the test room; pick it up with E like the other weapons.
- Hold the left mouse button: about 10 shots a second, instant hits (no visible bullet).
- Each bullet bores a small, deep hole (1×1 voxel, 6 deep) and does 12 damage to head/torso.
  Walls stop bullets; dead bodies and loose pieces still get holes.
- Recoil kicks the view up a little each shot and settles back; spread starts at about 0.5°
  and grows to about 3° while the trigger is held, shrinking back when you stop.
- Short muzzle flash (a brief light at the barrel).
- 30-round magazine. T reloads (about 2 s); an empty magazine reloads by itself when you try
  to fire. Spare ammo is unlimited for now. The HUD shows the rounds left (e.g. "Rifle 23/30").
- Held in the same hand as other items (no two-handed pose).

## 3. Tougher creature

- The creature gets three times the player's health: torso 300, head 90. The player's stays
  100/30. Limbs cut off by the voxels exactly as now.
- Each character can set its own health; the player keeps the defaults.

## 4. Climbing small steps

- Walking or hopping, the player and the creature step up any ledge up to 0.35 m on their own
  (no jump); crawling or wriggling, up to 0.15 m. Taller things (crates, 0.8 m+) still need a
  jump or block you.
- Stepping down small ledges stays snapped to the ground (no little falls).
- The room's ramp is moved so its bottom edge sits flush with the floor and its top meets
  the platform without a lip.

## Constraints

- Godot 4.8, GDScript, gl_compatibility renderer; tests run headless with `./run_tests.sh`.
- Keep the 18-creature performance test under its limit (the extra segments add meshes).
- The web build must load with no console errors.

## Left to the builder

Exact joint angles and animation curves (tune by eye in screenshots), the rifle's look and
pickup collider size, the recoil numbers within the ranges above, how step-up is detected.
