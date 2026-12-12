class_name Gun
extends Node
## Shoots whatever gun its holder carries: trigger (auto or semi), ammo, reload, spread, recoil,
## muzzle flash and aiming down the sights. All numbers come from the gun's GunData, so every
## gun shares this code. The holder passes where shots start and go (its camera), and turns
## `kicked` into view recoil.

signal kicked(pitch: float)  # view kick (+, per shot) or settle back (-), in radians

const FLASH_TIME := 0.05

var data: GunData          # null when not holding a gun
var item: ItemData         # the held gun item (keeps its ammo when dropped)
var shooter: Node          # who shoots (owner of the rays)
var exclude: LimbBody      # the shooter's own body: bullets pass through it
var muzzle: Node3D         # muzzle marker on the held model, for the flash
var reloading := 0.0       # seconds left of a reload
var spread := 0.0          # degrees, before the aiming multiplier
var ads := 0.0             # 0 hip .. 1 fully aimed down the sights
var since_shot := 99.0
var _cd := 0.0
var _recoil_left := 0.0
var _was_trigger := false
var _flash_t := 0.0
var _light: OmniLight3D
var _mesh: MeshInstance3D

func _ready() -> void:
	_light = OmniLight3D.new()
	_light.top_level = true
	_light.light_color = Color(1.0, 0.8, 0.45)
	_light.light_energy = 4.0
	_light.omni_range = 5.0
	_light.visible = false
	add_child(_light)
	_mesh = MeshInstance3D.new()
	_mesh.top_level = true
	var bm := BoxMesh.new()
	bm.size = Vector3(0.11, 0.11, 0.22)
	_mesh.mesh = bm
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.85, 0.4)
	_mesh.material_override = mat
	_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mesh.visible = false
	add_child(_mesh)

func flash_light() -> OmniLight3D:
	return _light

func flash_mesh() -> MeshInstance3D:
	return _mesh

## Takes up whatever the holder now has in hand (a non-gun or null puts the gun away).
func equip(it: ItemData) -> void:
	if it == item:
		return
	item = it
	data = GunData.by_id(it.id) if it else null
	reloading = 0.0
	ads = 0.0
	spread = data.spread_min if data else 0.0
	_cd = 0.0

func holding() -> bool:
	return data != null and item != null

func start_reload() -> void:
	if holding() and reloading <= 0.0 and item.ammo < data.mag:
		reloading = data.reload_time

## Spread right now, aiming included (degrees).
func current_spread() -> float:
	if not holding():
		return 0.0
	return spread * lerpf(1.0, data.ads_spread, ads)

## One frame. trigger: fire held down; aim: aim button held; from/dir: where shots go.
func tick(delta: float, trigger: bool, aim: bool, from: Vector3, dir: Vector3) -> void:
	since_shot += delta
	_cd -= delta
	if _flash_t > 0.0:
		_flash_t -= delta
		if _flash_t <= 0.0:
			_light.visible = false
			_mesh.visible = false
	if not holding():
		ads = 0.0
		_was_trigger = trigger
		return
	if reloading > 0.0:
		reloading -= delta
		if reloading <= 0.0:
			reloading = 0.0
			item.ammo = data.mag
	var want := 1.0 if aim and reloading <= 0.0 else 0.0
	ads = move_toward(ads, want, delta / data.ads_time)
	var pull := trigger and (data.automatic or not _was_trigger)
	_was_trigger = trigger
	var firing := trigger and reloading <= 0.0
	if pull and _cd <= 0.0 and reloading <= 0.0:
		if item.ammo <= 0:
			start_reload()
		else:
			_cd = data.fire_interval
			fire(from, dir)
	if not firing:
		spread = move_toward(spread, data.spread_min, data.spread_settle * delta)
	if _recoil_left > 0.0 and since_shot > 0.12:
		var back := minf(_recoil_left, data.recoil_settle * delta)
		_recoil_left -= back
		kicked.emit(-back)

## One shot from `from` along `dir` with the current spread: spends a round, kicks, widens the
## spread, flashes at the muzzle. Returns the limb hit ("" for a miss or a wall).
func fire(from: Vector3, dir: Vector3) -> String:
	if not holding() or reloading > 0.0 or item.ammo <= 0:
		return ""
	if exclude and not exclude.alive:
		return ""
	item.ammo -= 1
	var hit := shoot(from, from + dir.normalized() * data.reach, current_spread())
	spread = minf(spread + data.spread_grow, data.spread_max)
	var kick := data.recoil * lerpf(1.0, data.ads_recoil, ads)
	_recoil_left += kick
	kicked.emit(kick)
	since_shot = 0.0
	_show_flash(from, dir)
	return hit

## A bullet from `from` toward `point`, off by up to `spread_deg` degrees. Walls stop it; it
## bores a hole in the first voxel body part (live, dead or loose) on its way.
func shoot(from: Vector3, point: Vector3, spread_deg: float) -> String:
	var d := (point - from).normalized()
	if spread_deg > 0.0:
		var side := d.cross(Vector3.UP if absf(d.y) < 0.9 else Vector3.RIGHT).normalized()
		side = side.rotated(d, randf() * TAU)
		d = d.rotated(side, deg_to_rad(randf() * spread_deg))
	var hit := {}
	var limb := Attack.ray_limb(shooter, from, from + d * data.reach, exclude, hit)
	if limb != "":
		Attack.apply_hit(hit, d, data.wound, data.damage)
	return limb

func _show_flash(from: Vector3, dir: Vector3) -> void:
	var at := muzzle.global_position if muzzle and is_instance_valid(muzzle) else from + dir * 0.6
	var fwd := -muzzle.global_basis.z if muzzle and is_instance_valid(muzzle) else dir
	_light.global_position = at
	_mesh.global_transform = Transform3D(Basis.looking_at(fwd.normalized(), Vector3.UP if absf(fwd.normalized().y) < 0.99 else Vector3.RIGHT), at + fwd.normalized() * 0.06)
	_mesh.rotate_object_local(Vector3.BACK, randf() * TAU)
	_mesh.scale = Vector3.ONE * randf_range(0.8, 1.3)
	_light.visible = true
	_mesh.visible = true
	_flash_t = FLASH_TIME
