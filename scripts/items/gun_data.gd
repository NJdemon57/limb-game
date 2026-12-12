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
# model: [size, position, material name, optional euler rotation] boxes; materials: "gun",
# "polymer", "rubber", "grip", "wood", "steel", "glow" (sight dots that show in the dark)
var parts: Array = []
var muzzle := Vector3.ZERO     # where the flash appears
var sight_rear := Vector3.ZERO # bottom of the rear notch
var sight_front := Vector3.ZERO  # top of the front post
var grip := Vector3.ZERO       # where the hand holds it
var pickup_size := Vector3(0.1, 0.2, 0.6)  # collider when lying on the floor

static var _all := {}

## An AR-15 style rifle: flat-top upper with a rail, railed handguard, A2-style front sight
## tower, flip-up notch rear sight, curved 30-round magazine, collapsible stock. ~1.08 m long.
static func rifle() -> GunData:
	var g := GunData.new()
	g.id = "rifle"
	g.display_name = "Rifle"
	g.spread_min = 3.0      # hip fire: fine up close, misses at range
	g.spread_max = 6.0
	g.spread_grow = 0.3
	g.spread_settle = 8.0
	g.ads_spread = 0.1      # aimed: 0.3 deg first shot
	var p := [
		# receivers
		[Vector3(0.05, 0.05, 0.28), Vector3(0, 0.035, 0.0), "gun"],          # upper receiver
		[Vector3(0.022, 0.01, 0.28), Vector3(0, 0.065, 0.0), "gun"],         # top rail
		[Vector3(0.046, 0.04, 0.2), Vector3(0, -0.01, 0.02), "gun"],         # lower receiver
		[Vector3(0.002, 0.018, 0.055), Vector3(0.026, 0.038, -0.005), "steel"],  # ejection port (bolt)
		[Vector3(0.012, 0.014, 0.02), Vector3(0.029, 0.04, 0.07), "gun"],    # forward assist
		[Vector3(0.04, 0.01, 0.025), Vector3(0, 0.055, 0.145), "gun"],       # charging handle
		[Vector3(0.006, 0.01, 0.012), Vector3(-0.026, 0.0, 0.06), "steel"],  # safety
		[Vector3(0.006, 0.012, 0.012), Vector3(0.025, -0.01, -0.03), "gun"],  # magazine release
		# magazine: well, then a curve forward
		[Vector3(0.048, 0.05, 0.075), Vector3(0, -0.05, -0.055), "gun"],
		[Vector3(0.04, 0.08, 0.065), Vector3(0, -0.11, -0.057), "polymer", Vector3(0.12, 0, 0)],
		[Vector3(0.04, 0.07, 0.065), Vector3(0, -0.175, -0.074), "polymer", Vector3(0.35, 0, 0)],
		# grip and trigger
		[Vector3(0.035, 0.1, 0.045), Vector3(0, -0.075, 0.1), "polymer", Vector3(-0.3, 0, 0)],
		[Vector3(0.01, 0.008, 0.07), Vector3(0, -0.058, 0.045), "gun"],      # trigger guard
		[Vector3(0.006, 0.022, 0.006), Vector3(0, -0.04, 0.04), "steel"],    # trigger
		# stock
		[Vector3(0.03, 0.03, 0.12), Vector3(0, 0.03, 0.2), "gun"],           # buffer tube
		[Vector3(0.045, 0.065, 0.13), Vector3(0, 0.02, 0.3), "polymer"],     # stock body
		[Vector3(0.04, 0.03, 0.1), Vector3(0, -0.025, 0.31), "polymer", Vector3(-0.25, 0, 0)],  # stock toe
		[Vector3(0.047, 0.12, 0.02), Vector3(0, -0.005, 0.37), "rubber"],    # butt pad
		# handguard with rails and side slots
		[Vector3(0.056, 0.056, 0.3), Vector3(0, 0.03, -0.29), "gun"],
		[Vector3(0.022, 0.01, 0.3), Vector3(0, 0.063, -0.29), "gun"],        # top rail
		[Vector3(0.01, 0.022, 0.3), Vector3(0.032, 0.03, -0.29), "gun"],     # side rails
		[Vector3(0.01, 0.022, 0.3), Vector3(-0.032, 0.03, -0.29), "gun"],
		[Vector3(0.022, 0.01, 0.3), Vector3(0, -0.003, -0.29), "gun"],       # bottom rail
		# barrel, front sight tower, flash hider
		[Vector3(0.022, 0.022, 0.24), Vector3(0, 0.03, -0.56), "gun"],
		[Vector3(0.03, 0.034, 0.03), Vector3(0, 0.03, -0.47), "gun"],        # gas block
		[Vector3(0.018, 0.05, 0.022), Vector3(0, 0.066, -0.47), "gun"],      # sight tower
		[Vector3(0.005, 0.016, 0.006), Vector3(0, 0.097, -0.47), "gun"],     # front post
		[Vector3(0.006, 0.006, 0.006), Vector3(0, 0.105, -0.47), "glow"],    # post dot
		[Vector3(0.005, 0.03, 0.02), Vector3(0.013, 0.096, -0.47), "gun"],   # post wings
		[Vector3(0.005, 0.03, 0.02), Vector3(-0.013, 0.096, -0.47), "gun"],
		[Vector3(0.03, 0.03, 0.06), Vector3(0, 0.03, -0.71), "gun"],         # flash hider
		[Vector3(0.032, 0.006, 0.03), Vector3(0, 0.03, -0.715), "polymer"],  # its slots
		# flip-up rear sight on the rail: a base up to the notch, two ears with dots
		[Vector3(0.032, 0.035, 0.02), Vector3(0, 0.0875, 0.11), "gun"],
		[Vector3(0.01, 0.015, 0.02), Vector3(0.011, 0.1125, 0.11), "gun"],
		[Vector3(0.01, 0.015, 0.02), Vector3(-0.011, 0.1125, 0.11), "gun"],
		[Vector3(0.004, 0.004, 0.003), Vector3(0.011, 0.1125, 0.099), "glow"],
		[Vector3(0.004, 0.004, 0.003), Vector3(-0.011, 0.1125, 0.099), "glow"],
	]
	# centre the model on its pickup box
	var o := Vector3(0, 0.04, 0.17)
	for part in p:
		part[1] += o
	g.parts = p
	g.muzzle = Vector3(0, 0.03, -0.74) + o
	g.sight_rear = Vector3(0, 0.105, 0.11) + o
	g.sight_front = Vector3(0, 0.105, -0.47) + o
	g.grip = Vector3(0, -0.075, 0.1) + o
	g.pickup_size = Vector3(0.075, 0.33, 1.15)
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
