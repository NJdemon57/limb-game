# Crouch — short design

**Why:** a slower, sneakier way to move in a horror game, and a way under low gaps.

- **Key:** hold C. Desktop (non-browser) builds also take Ctrl. The browser can't use Ctrl,
  because Ctrl+W closes the tab and pages can't stop it.
- **Speed:** 2.5 m/s (half of walking), and no running while crouched (no stamina used).
- **Height:** the body shrinks to 1.25 m, so you fit under low gaps. You can't stand up
  while something is above your head; you stay crouched until there's room.
- **Look:** deep squat with bent knees and a hunched back; the camera drops in both views.
- **Stealth:** a sleeping creature wakes at 3.5 m instead of 7 m while you're crouched.
  Hurting it still wakes it.
- **Only on two legs:** hopping, crawling and wriggling are already low.
- **HUD:** the movement label reads "Crouching".

**Approaches considered:** hold vs. toggle (hold picked: standard, and you can't forget
you're crouched); Ctrl in the browser (rejected: Ctrl+W closes the tab).
