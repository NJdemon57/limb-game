# AR-15 style rifle model, wider hip-fire spread — design and plan

**Why (user):** a better, more detailed rifle model in the AR-15 style; hip fire should spread
more so long-range hits need aiming down the sights.

## Design
- Replace the rifle's voxel-box model in `GunData.rifle()` with an AR-15 style one (~1.08 m):
  flat-top upper with a top rail, lower receiver, curved 30-round magazine (two tilted boxes),
  angled pistol grip, trigger and guard, buffer tube and collapsible stock with butt pad,
  railed handguard with side slots, A2-style front sight tower over the barrel (post + glow
  dot, protective wings), flash hider, ejection port, forward assist, charging handle, flip-up
  rear sight with a notch and glow dots. Black anodized metal, dark polymer furniture.
- Model parts may now carry a rotation (`[size, position, material, euler]`), so pieces can be
  angled (grip, magazine).
- The model is centred on its pickup collider box.
- Spread (degrees): hip 3.0 first shot, up to 6.0 sustained (grows 0.3 a shot, settles 8/s);
  aiming multiplies by 0.1 (0.3 first shot). At 25 m a hip shot usually misses a torso; an aimed
  shot hits it. At 5 m hip fire still mostly hits.

## Plan (TDD)
1. Tests: detailed model (>= 25 parts, angled pieces, all inside the pickup box), sights and
   muzzle markers still right, spread numbers make 25 m hip misses / ADS hits, 5 m hip hits.
2. Rotation support in `Pickup.make_visual`; new parts and markers in `GunData.rifle()`;
   new spread numbers. Update `test_rifle.gd` spread test to read the gun's numbers.
3. Full suite, screenshots (hip, ADS, third person), commit, push, publish.
