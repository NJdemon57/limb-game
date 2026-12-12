# Gun system: muzzle flash, aim down sights, reusable guns — design

**Why:** FPS-style gun feel, and a base that every future gun reuses, so a new gun is data,
not new code. Approved by the user ("lesgo") as proposed.

## Approaches
- **A. Gun data + one shared Gun component (picked).** Each gun is one `GunData` entry: stats
  plus a voxel-box model with marked muzzle, rear sight and front sight points. One `Gun`
  component does firing, reload, recoil, spread, flash and aiming for every gun; creatures can
  use it later. A new gun = one entry.
- B. Base class + one subclass per gun: more freedom per gun, but code per gun. Rejected.

## Behaviour
- Bullets come from the camera through the crosshair (as now), in both views.
- The muzzle flash (light + a short bright flash mesh) appears at the model's muzzle point, in
  first and third person.
- **ADS: hold right mouse.**
  - First person: the gun slides up to the eye so the rear notch and front post line up exactly
    on the screen centre; crosshair hidden; FOV 70 -> the gun's ADS FOV (rifle 50); walk slower
    (rifle x0.6, no running).
  - Third person: camera comes in over the right shoulder and zooms; the body faces the aim and
    shoulders the gun; crosshair stays.
  - Spread and recoil are much smaller while aiming (per gun multipliers).
  - Reloading drops the aim. Melee weapons can't aim.
- While aiming, the gun is placed relative to the camera (so sights always line up), blended
  from its in-hand placement; the arm follows it roughly. No IK.
- Voxel iron sights on the rifle: rear notch (two small blocks on a base) and front post.
- The HUD ammo line is generic: "<Name> <ammo>/<mag>".
- Semi-automatic guns fire once per click (supported by the data; no new gun added now).

## Not now
Two-handed hold, tracers, new guns. The rifle moves onto the system with its current numbers.
