# Melee swings and hit reactions — design

**Why:** game feel. Attacks should look and feel like they have weight, and bodies should
react where they get hit. Approved by the user as proposed.

## Swings (player)
- Every melee attack plays a timed swing: wind-up, strike, follow-through, back to the pose.
  - Knife: quick short slash (~0.08 s wind-up, strike at 0.10 s, done by 0.30 s).
  - Sword: wide, heavy slash (~0.18 s wind-up, strike at 0.22 s, done by 0.55 s); the torso
    twists into it.
  - Stick: like a lighter sword. Fist: a punch (elbow straightens). Headbutt: head drives forward.
- **The hit lands at the strike moment, not on the click**, aimed at where the crosshair points
  at that moment.
- Slashes alternate direction (right-to-left, then left-to-right).
- Visible in both views; in first person the arm sweeps across the screen.
- A new swing can't start before the weapon's cooldown; the bow and rifle are unchanged.

## Hit reactions (everyone: player and creatures)
- The hit part springs away from the impact and wobbles back (a damped spring on its pose):
  the push turns it around its joint the way a real shove would (hit on the left shoulder →
  torso twists back on the left; head shot → head snaps back; leg hit → leg kicks back).
  Hits on limbs also nudge the torso a little.
- Strength depends on the weapon: bullet = sharp small jolt; knife < arrow/bite < fist/stick <
  claw < sword.
- Knock-back: the body is pushed away from the hit and briefly can't steer (stagger):
  bullet ~0.6 m/s for 0.06 s … sword ~2.5 m/s for 0.35 s. Sustained rifle fire makes a
  creature stutter backward.
- The player's camera jolts when the player is hit.
- Dead bodies and loose pieces get a physical push from hits.

## Approaches
Pose-space springs on top of the procedural animation (picked: cheap, works with the existing
pose system, no physics instability) vs. partial physical ragdoll while alive (rejected: the
"ragdoll only when dead" rule).
