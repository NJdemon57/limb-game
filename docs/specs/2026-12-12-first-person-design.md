# First-person view — short design

**Why:** let the player see the world through their own eyes in the horror setting, with
their own (damageable) arm and feet in view.

**Approved behaviour**
- V toggles first/third person. The game starts in third person.
- First person: camera at the eyes (follows the head, so it drops when crawling or
  wriggling), snapped to the head with no lag so it never ends up inside the body.
- The body turns with the camera in first person (it faces where you look).
- Own head is hidden but still casts a shadow.
- The real right arm (left if the right doesn't work, nothing with no arms) is held forward
  in the lower right of the view while walking/hopping; wounds, stumps and the held item show.
- Looking down shows the feet: in first person you can look further down (-1.45 rad), and the
  camera leans forward and down with the downward look (up to 0.3 m forward, 0.12 m down)
  like a real neck bend, so the torso doesn't block the view.
- Aiming is unchanged (from the screen centre).
- On death the view goes back to third person so you see your body fall.

**Approaches considered:** a separate viewmodel arm (classic FPS) vs. the real body. Picked the
real body: wounds and lost hands show for free, and feet/shadow come from the same body.
