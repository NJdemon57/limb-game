class_name GunData
extends RefCounted
## Everything that makes one gun: numbers, its voxel-box model and the marked points on it.
## A new gun is a new entry here (or register() at runtime); the Gun component does the rest.
## Model space: the barrel points along -Z, up is +Y, the hand holds it at `grip`.

var id := ""
var display_name := ""
var hands := 1
var mag := 30
var automatic := true
var fire_interval := 0.1       # s between shots
var reload_time := 2.0
var reach := 80.0
var wound: int = Wound.Kind.BULLET
var damage := 12.0             # against head and torso only
var spread_min := 0.5          # degrees, first shot
var spread_max := 3.0          # degrees, after holding the trigger a while
var spread_grow := 0.25        # per shot
var spread_settle := 4.0       # degrees per second back toward spread_min
var recoil := 0.008            # view kick per shot (rad)
var recoil_settle := 0.3       # rad/s back down once the trigger is released
# aiming down the sights
var ads_fov := 50.0
var ads_time := 0.18           # s to bring the sights up
var ads_spread := 0.2          # spread multiplier while aiming
var ads_recoil := 0.6          # recoil multiplier while aiming
var ads_move := 0.6            # walking speed multiplier while aiming
var eye_relief := 0.25         # m from the eye to the rear sight while aiming
# model: [size, position, material name] boxes; materials: "gun", "grip", "wood", "steel",
# "glow" (sight dots that show in the dark)
var parts: Array = []
var muzzle := Vector3.ZERO     # where the flash appears
var sight_rear := Vector3.ZERO # bottom of the rear notch
var sight_front := Vector3.ZERO  # top of the front post
var grip := Vector3.ZERO       # where the hand holds it
var pickup_size := Vector3(0.1, 0.2, 0.6)  # collider when lying on the floor

static var _all := {}

static func rifle() -> GunData:
	var g := GunData.new()
	g.id = "rifle"
	g.display_name = "Rifle"
	g.parts = [
		[Vector3(0.07, 0.1, 0.5), Vector3(0, 0, -0.05), "gun"],          # receiver
		[Vector3(0.035, 0.035, 0.36), Vector3(0, 0.02, -0.48), "gun"],   # barrel
		[Vector3(0.06, 0.15, 0.07), Vector3(0, -0.11, -0.12), "gun"],    # magazine
		[Vector3(0.05, 0.1, 0.05), Vector3(0, -0.08, 0.08), "grip"],     # pistol grip
		[Vector3(0.06, 0.12, 0.24), Vector3(0, -0.02, 0.32), "wood"],    # stock
		# rear sight: a base with two small ears, the notch between them, a glowing dot on each
		[Vector3(0.04, 0.0275, 0.015), Vector3(0, 0.06375, 0.15), "gun"],
		[Vector3(0.01, 0.016, 0.015), Vector3(0.0145, 0.0855, 0.15), "gun"],
		[Vector3(0.01, 0.016, 0.015), Vector3(-0.0145, 0.0855, 0.15), "gun"],
		[Vector3(0.005, 0.005, 0.003), Vector3(0.0145, 0.0855, 0.142), "glow"],
		[Vector3(0.005, 0.005, 0.003), Vector3(-0.0145, 0.0855, 0.142), "glow"],
		# front post on the barrel, a glowing dot on its tip: the aim point
		[Vector3(0.006, 0.036, 0.01), Vector3(0, 0.0555, -0.62), "gun"],
		[Vector3(0.007, 0.007, 0.007), Vector3(0, 0.0775, -0.62), "glow"],
	]
	g.muzzle = Vector3(0, 0.02, -0.66)
	g.sight_rear = Vector3(0, 0.0775, 0.15)
	g.sight_front = Vector3(0, 0.0775, -0.62)
	g.grip = Vector3(0, -0.08, 0.08)
	g.pickup_size = Vector3(0.1, 0.22, 1.0)
	return g

static func _ensure() -> void:
	if _all.is_empty():
		for g in [rifle()]:
			_all[g.id] = g

static func register(g: GunData) -> void:
	_ensure()
	_all[g.id] = g

static func unregister(gun_id: String) -> void:
	_all.erase(gun_id)

static func by_id(gun_id: String) -> GunData:
	_ensure()
	return _all.get(gun_id)

static func is_gun(item_id: String) -> bool:
	return by_id(item_id) != null
