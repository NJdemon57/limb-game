# Prototype 1: Damageable Bodies — Design

## Intent
The game: a co-op, Lethal Company-style looting game in creature-filled facilities, where
players AND creatures have voxel bodies that lose limbs individually (Clone Drone-style).
Limb loss changes how you move and what you can do, creating funny and scary emergent moments.

This prototype answers one question: **is losing limbs fun and readable to control?**
It is a throwaway test of the riskiest mechanic, not the start of the real codebase
(though good pieces may be kept later).

## Approaches considered
- **Godot 4 (chosen):** Claude can install, run, test and export it in the cloud session, so
  each build arrives as a playable web link. Free, beginner-friendly, built-in multiplayer.
- **Unity:** bigger ecosystem, but Claude can't run it here: every change would need the user
  to test and report back. Rejected for speed.

## Goals
- One player character built from blocky voxel-style parts: head, torso, 2 arms, 2 legs.
- Third-person movement (walk, jump, look) that **adapts to missing limbs**:
  - 2 legs: normal walk/run/jump
  - 1 leg: hopping — slower, bouncy, worse jumps
  - 0 legs: crawling/dragging with arms — very slow
  - 0 legs + 0 arms: can only wriggle/roll
- Arms gate actions:
  - 2 arms: can use a two-handed item (a bow)
  - 1 arm: one-handed item only (e.g. a stick/flashlight); bow unusable
  - 0 arms: can't hold anything
- Lost limbs fall off as physics objects you can see on the floor.
- **Death = ragdoll.** When a player or creature dies, its body (with whatever limbs it still
  has) becomes a jointed physics ragdoll that collapses and lies on the floor. Can be pushed.
- **Alive = natural procedural animation.** While controlled, movement is animated in code
  (legs stepping, hop rhythm, arm-dragging crawl, body sway), not ragdoll, but it must look
  natural and weighty, not robotic.
- Debug keys to remove any limb instantly, kill the character (to see the ragdoll), and reset, so every state can be tried quickly.
- One simple creature with the same limb system: chases the player, and its movement also
  degrades as it loses limbs (player can damage it, e.g. by hitting a limb).
- A small grey-box room to move around in.
- Exported to web so the user can play it from a link.

## Non-goals (for this test)
- Multiplayer, loot, facilities, ship, horror atmosphere, sound, real art, menus, saving.
- Real voxel destruction (chipping voxels off a limb) — limbs are whole parts for now.

## Anti-goals
- Movement that feels like just a speed multiplier. Each limb state must *feel* different.
- Missing limbs that the player can't easily notice on screen.
- Stiff, robotic-looking live animation, or deaths that just make the body vanish/freeze.

## Claude's calls (correct any)
- Godot 4 stable (latest), GDScript.
- Bodies are simple boxes styled like voxels; real MagicaVoxel models come later.
- Third-person camera.
- Alive: procedural animation in code (decided with user: ragdoll while controlling adds
  little if animation looks natural). Dead: real ragdoll (user: important for atmosphere).
  Also easier to sync over the network later.
- Project lives in /home/user/limb-game.

## Left to the builder
Exact speeds, hop rhythm, controls layout, creature behaviour details.
