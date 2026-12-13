class_name SewerBuilder
extends RefCounted
## Builds the sewer atmosphere map in code (see docs/specs/2026-12-13-sewer-map-design.md):
## a back alley with an open manhole, a shaft and ladder down into brick sewer tunnels with a
## dirty water channel, a junction basin, and behind a doorway the abandoned labs of a hidden
## facility. Walkway level is y = 0, the street is y = 6.

const STREET_Y := 6.0
const MANHOLE := Vector3(-3.0, 6.0, 5.3)
const LADDER_BOTTOM := Vector3(-3.0, 0.05, 5.4)
## Points of interest for the camera's 1–9 keys (floor positions) and the way to face at each.
const POIS := [
	Vector3(-8.0, 6.0, 5.0),     # 1 street, spawn
	Vector3(-3.0, 0.0, 4.2),     # 2 bottom of the shaft
	Vector3(15.0, 0.0, 1.5),     # 3 tunnel A
	Vector3(45.0, 0.0, 5.2),     # 4 junction
	Vector3(46.5, 0.0, -13.0),   # 5 tunnel B by the facility door
	Vector3(60.0, 0.0, -18.0),   # 6 facility corridor
	Vector3(60.0, 0.0, -22.0),   # 7 lab 1
	Vector3(76.0, 0.0, -18.0),   # 8 lab 3
	Vector3(22.0, 0.0, -4.0),    # 9 maintenance room
]
const POI_YAWS := [-PI / 2, 0.0, -PI / 2, 0.0, 0.0, -PI / 2, 0.0, -PI / 2, 0.0]
const SPAWN := Vector3(-8.0, 6.0, 5.0)
const SPAWN_YAW := -PI / 2

# tunnel cross-section (local: u along, v across to the right, y up)
const HALF_W := 2.2       # inner half width
const WALL_T := 0.3
const WALL_H := 2.4       # straight wall height, the vault starts here
const CH_HALF := 0.8      # half width of the water channel
const CH_BOTTOM := -0.6
const WATER_Y := -0.35
const VAULT_FACETS := 12
const DOOR_W := 1.2
const DOOR_H := 2.1

## Doorways built so far: {pos (centre of the wall at floor level), normal (through the wall)}.
static var DOORS: Array = []

var root: Node3D
var kit: LevelKit
var m := {}
var rng := RandomNumberGenerator.new()

static func build(parent: Node3D) -> void:
	DOORS = []
	var b := SewerBuilder.new()
	b.root = parent
	b.kit = LevelKit.new(parent)
	b.rng.seed = 7071
	b._materials()
	b._environment()
	b._street()
	b._tunnel("TunnelA", Vector3(-7, 0, 0), Vector3.RIGHT, 46.0, [[4.0, 1], [19.0, 1], [29.0, -1]],
		[[6.0, 1, "on"], [16.0, -1, "dead"], [26.0, 1, "shadow"], [36.0, -1, "flicker"], [43.5, 1, "on"]],
		Vector2(-1, 0), [27.0], "outflow", "open")
	b._tunnel("TunnelB", Vector3(45, 0, -6), Vector3.FORWARD, 28.0, [[12.0, 1], [20.0, -1]],
		[[3.5, -1, "on"], [13.5, 1, "shadow"], [23.0, -1, "dead"]],
		Vector2(0, 1), [5.0], "open", "rubble")
	b._junction()
	b._shaft_room()
	b._closet("ClosetA", Vector2(10.8, 2.8), Vector2(13.2, 4.8), "n", 12.0)
	b._closet("ClosetB", Vector2(39.8, -27.2), Vector2(42.2, -24.8), "e", -26.0)
	b._maintenance()
	b._facility()

# ---------------------------------------------------------------- materials & environment

func _materials() -> void:
	m.brick = SewerMaterials.brick()
	m.brick_dark = SewerMaterials.brick(Color(0.22, 0.15, 0.11), Color(0.17, 0.12, 0.09))
	m.brick_street = SewerMaterials.brick(Color(0.3, 0.22, 0.18), Color(0.24, 0.2, 0.18))
	m.concrete = SewerMaterials.concrete()
	m.concrete_dry = SewerMaterials.concrete(Color(0.33, 0.33, 0.31), 0.0)
	m.asphalt = SewerMaterials.concrete(Color(0.14, 0.14, 0.15), 0.7)
	m.tiles_wall = SewerMaterials.tiles(Color(0.46, 0.5, 0.47), 0.25, 0.07)
	m.tiles_floor = SewerMaterials.tiles(Color(0.34, 0.35, 0.33), 0.4, 0.05)
	m.rust = SewerMaterials.plain(Color(0.3, 0.17, 0.1), 0.7, 0.5)
	m.steel = SewerMaterials.plain(Color(0.4, 0.42, 0.44), 0.45, 0.7)
	m.dark_metal = SewerMaterials.plain(Color(0.12, 0.12, 0.13), 0.6, 0.6)
	m.grate = SewerMaterials.plain(Color(0.16, 0.15, 0.14), 0.55, 0.7)
	m.yellow = SewerMaterials.plain(Color(0.55, 0.45, 0.08), 0.6, 0.3)
	m.wood = SewerMaterials.plain(Color(0.28, 0.2, 0.13), 0.9)
	m.white = SewerMaterials.plain(Color(0.7, 0.7, 0.66), 0.5)
	m.paper = SewerMaterials.plain(Color(0.75, 0.73, 0.66), 0.95)
	m.lab_bench = SewerMaterials.plain(Color(0.2, 0.22, 0.22), 0.35, 0.2)
	m.cabinet = SewerMaterials.plain(Color(0.36, 0.4, 0.38), 0.6, 0.4)
	m.green_paint = SewerMaterials.plain(Color(0.1, 0.2, 0.12), 0.8)
	m.black = SewerMaterials.plain(Color(0.03, 0.03, 0.03), 0.9)
	m.rubber = SewerMaterials.plain(Color(0.05, 0.05, 0.05), 0.85)
	m.stain = SewerMaterials.plain(Color(0.14, 0.06, 0.04), 0.35)
	m.glass = SewerMaterials.glass()
	m.fixture_off = SewerMaterials.plain(Color(0.25, 0.24, 0.2), 0.5)
	m.lamp_warm = SewerMaterials.glow(Color(1.0, 0.62, 0.3), 3.0)
	m.lamp_cool = SewerMaterials.glow(Color(0.85, 0.95, 1.0), 2.5)
	m.lamp_red = SewerMaterials.glow(Color(1.0, 0.08, 0.05), 3.0)
	m.specimen = SewerMaterials.glow(Color(0.25, 0.6, 0.35), 0.6)
	m.screen = SewerMaterials.glow(Color(0.2, 0.9, 0.45), 1.4)
	m.window = SewerMaterials.glow(Color(1.0, 0.75, 0.45), 1.2)
	m.water_a = SewerMaterials.water(Vector2(-1, 0))
	m.water_b = SewerMaterials.water(Vector2(0, 1))
	m.water_pool = SewerMaterials.water(Vector2(0.25, 0.15))

func _environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.01, 0.012, 0.016)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.11, 0.12, 0.13)
	env.ambient_light_energy = 0.55
	env.fog_enabled = true
	env.fog_light_color = Color(0.03, 0.035, 0.035)
	env.fog_density = 0.045
	env.glow_enabled = true
	env.glow_intensity = 0.6
	env.glow_bloom = 0.05
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.1
	var we := WorldEnvironment.new()
	we.name = "Environment"
	we.environment = env
	root.add_child(we)

# ---------------------------------------------------------------- helpers

static func _xf(pos: Vector3, rot := Vector3.ZERO) -> Transform3D:
	return Transform3D(Basis.from_euler(rot), pos)

func _group(node_name: String) -> Node3D:
	var n := Node3D.new()
	n.name = node_name
	root.add_child(n)
	return n

## A straight wall from a to b (centre line at floor level), with gaps: [distance from a, width, top].
func _wall_run(mat: Material, a: Vector3, b: Vector3, thick: float, y0: float, y1: float, gaps: Array = []) -> void:
	var d := b - a
	d.y = 0.0
	var length := d.length()
	if length < 0.001:
		return
	var dir := d / length
	var basis := Basis(dir, Vector3.UP, dir.cross(Vector3.UP))
	var cuts: Array = []
	for g in gaps:
		var s := clampf(g[0] - g[1] * 0.5, 0.0, length)
		var e := clampf(g[0] + g[1] * 0.5, 0.0, length)
		if e > s:
			cuts.append([s, e, g[2]])
	cuts.sort_custom(func(p, q): return p[0] < q[0])
	var seg := func(s: float, e: float, ya: float, yb: float) -> void:
		if e - s < 0.001 or yb - ya < 0.001:
			return
		var c := a + dir * ((s + e) * 0.5) + Vector3.UP * ((ya + yb) * 0.5)
		kit.box(mat, Vector3(e - s, yb - ya, thick), Transform3D(basis, c))
	var t := 0.0
	for c in cuts:
		if c[0] > t:
			seg.call(t, c[0], y0, y1)
		seg.call(c[0], c[1], c[2], y1)
		t = maxf(t, c[1])
	if t < length:
		seg.call(t, length, y0, y1)

func _light(parent: Node3D, pos: Vector3, color: Color, energy: float, range_m: float, shadow := false) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.position = pos
	l.light_color = color
	l.light_energy = energy
	l.omni_range = range_m
	l.omni_attenuation = 1.4
	l.shadow_enabled = shadow
	l.distance_fade_enabled = true
	l.distance_fade_begin = 35.0
	l.distance_fade_length = 10.0
	parent.add_child(l)
	return l

## A lamp fixture with its light. state: "on", "shadow" (on, casts shadows), "flicker", "dead".
func _lamp(parent: Node3D, pos: Vector3, fixture: Transform3D, size: Vector3, glow: StandardMaterial3D,
		color: Color, energy: float, range_m: float, state: String) -> void:
	if state == "dead":
		kit.box(m.fixture_off, size, fixture, false)
		return
	var mat := glow
	if state == "flicker":
		mat = glow.duplicate()
	kit.box(mat, size, fixture, false)
	var l := _light(parent, pos, color, energy, range_m, state == "shadow")
	if state == "flicker":
		var f := LightFlicker.new()
		f.glow_mat = mat
		f.rng.seed = int(pos.x * 31.0 + pos.z * 17.0)
		l.add_child(f)

func _sign(parent: Node3D, text: String, pos: Vector3, yaw: float, size := 48, color := Color(0.8, 0.78, 0.7)) -> void:
	var l := Label3D.new()
	l.text = text
	l.font_size = size
	l.pixel_size = 0.004
	l.position = pos
	l.rotation.y = yaw
	l.modulate = color
	l.shaded = true
	l.double_sided = false
	l.outline_size = 0
	parent.add_child(l)

func _cyl(mat: Material, r: float, h: float, xf: Transform3D, sides := 12) -> void:
	var c := CylinderMesh.new()
	c.top_radius = r
	c.bottom_radius = r
	c.height = h
	c.radial_segments = sides
	c.rings = 1
	kit.mesh(mat, c, xf)

func _papers(rect: Rect2, count: int, y := 0.005) -> void:
	for i in count:
		var p := Vector3(rng.randf_range(rect.position.x, rect.end.x), y, rng.randf_range(rect.position.y, rect.end.y))
		kit.box(m.paper, Vector3(0.21, 0.003, 0.29), _xf(p, Vector3(0, rng.randf() * TAU, 0)), false)

## A table: top at height h, four legs.
func _table(mat_top: Material, mat_leg: Material, c: Vector3, size: Vector3, yaw := 0.0, collide := true) -> void:
	var b := Basis(Vector3.UP, yaw)
	kit.box(mat_top, Vector3(size.x, 0.05, size.z), Transform3D(b, c + Vector3(0, size.y - 0.025, 0)), collide)
	for sx in [-1, 1]:
		for sz in [-1, 1]:
			var o := b * Vector3(sx * (size.x * 0.5 - 0.06), 0, sz * (size.z * 0.5 - 0.06))
			kit.box(mat_leg, Vector3(0.05, size.y - 0.05, 0.05), Transform3D(b, c + o + Vector3(0, (size.y - 0.05) * 0.5, 0)), false)

func _stool(c: Vector3, fallen := false) -> void:
	if fallen:
		var xf := _xf(c + Vector3(0, 0.18, 0), Vector3(PI / 2, rng.randf() * TAU, 0))
		_cyl(m.steel, 0.17, 0.04, xf.translated_local(Vector3(0, 0.3, 0)))
		_cyl(m.steel, 0.025, 0.6, xf)
	else:
		_cyl(m.steel, 0.17, 0.04, _xf(c + Vector3(0, 0.62, 0)))
		_cyl(m.steel, 0.025, 0.6, _xf(c + Vector3(0, 0.3, 0)))

func _shelf(c: Vector3, size: Vector3, yaw: float, levels := 4, load_chance := 0.6) -> void:
	var b := Basis(Vector3.UP, yaw)
	for lv in levels:
		var y := 0.15 + lv * (size.y - 0.2) / (levels - 1)
		kit.box(m.steel, Vector3(size.x, 0.03, size.z), Transform3D(b, c + Vector3(0, y, 0)), false)
		var x := -size.x * 0.5 + 0.1
		while x < size.x * 0.5 - 0.25:
			var w := rng.randf_range(0.2, 0.45)
			if rng.randf() < load_chance and x + w < size.x * 0.5:
				var h := rng.randf_range(0.15, 0.32)
				var mat: Material = [m.wood, m.cabinet, m.white, m.paper][rng.randi() % 4]
				kit.box(mat, Vector3(w, h, size.z * 0.8), Transform3D(b * Basis(Vector3.UP, rng.randf_range(-0.15, 0.15)), c + b * Vector3(x + w * 0.5, y + h * 0.5 + 0.015, 0)), false)
			x += w + 0.05
	for sx in [-1, 1]:
		for sz in [-1, 1]:
			kit.box(m.steel, Vector3(0.04, size.y, 0.04), Transform3D(b, c + b * Vector3(sx * size.x * 0.5, size.y * 0.5, sz * size.z * 0.5)), false)
	kit.collider(Vector3(size.x, size.y, size.z), Transform3D(b, c + Vector3(0, size.y * 0.5, 0)))

## A rectangular room on the floor (y 0) with walls outside lo..hi, a ceiling at h and doorways:
## [side ("n","s","w","e"), position along that wall (world x for n/s, world z for w/e)].
func _room(node_name: String, lo: Vector2, hi: Vector2, h: float, floor_mat: Material, wall_mat: Material,
		ceil_mat: Material, doors: Array, hole := Rect2()) -> Node3D:
	var n := _group(node_name)
	var t := WALL_T
	kit.block(floor_mat, Vector3(lo.x - t, -0.3, lo.y - t), Vector3(hi.x + t, 0, hi.y + t))
	if hole.size == Vector2.ZERO:
		kit.block(ceil_mat, Vector3(lo.x - t, h, lo.y - t), Vector3(hi.x + t, h + t, hi.y + t))
	else:
		var hl := hole.position
		var hh := hole.end
		kit.block(ceil_mat, Vector3(lo.x - t, h, lo.y - t), Vector3(hl.x, h + t, hi.y + t))
		kit.block(ceil_mat, Vector3(hh.x, h, lo.y - t), Vector3(hi.x + t, h + t, hi.y + t))
		kit.block(ceil_mat, Vector3(hl.x, h, lo.y - t), Vector3(hh.x, h + t, hl.y))
		kit.block(ceil_mat, Vector3(hl.x, h, hh.y), Vector3(hh.x, h + t, hi.y + t))
	var sides := {
		"n": [Vector3(lo.x - t, 0, lo.y - t * 0.5), Vector3(hi.x + t, 0, lo.y - t * 0.5), Vector3(0, 0, -1)],
		"s": [Vector3(lo.x - t, 0, hi.y + t * 0.5), Vector3(hi.x + t, 0, hi.y + t * 0.5), Vector3(0, 0, 1)],
		"w": [Vector3(lo.x - t * 0.5, 0, lo.y), Vector3(lo.x - t * 0.5, 0, hi.y), Vector3(-1, 0, 0)],
		"e": [Vector3(hi.x + t * 0.5, 0, lo.y), Vector3(hi.x + t * 0.5, 0, hi.y), Vector3(1, 0, 0)],
	}
	for s in sides:
		var a: Vector3 = sides[s][0]
		var b: Vector3 = sides[s][1]
		var gaps: Array = []
		for d in doors:
			if d[0] != s:
				continue
			var along: float = (d[1] - a.x) if s in ["n", "s"] else (d[1] - a.z)
			gaps.append([along, DOOR_W, DOOR_H])
			var pos := a + (b - a).normalized() * along
			DOORS.append({"pos": pos, "normal": sides[s][2]})
		_wall_run(wall_mat, a, b, t, 0.0, h, gaps)
	return n

# ---------------------------------------------------------------- street & shaft

func _street() -> void:
	var n := _group("Street")
	var y := STREET_Y
	var hx0 := MANHOLE.x - 0.5
	var hx1 := MANHOLE.x + 0.5
	var hz0 := MANHOLE.z - 0.5
	var hz1 := MANHOLE.z + 0.5
	# asphalt with a square hole for the shaft
	kit.block(m.asphalt, Vector3(-14, y - 0.4, 1), Vector3(hx0, y, 9))
	kit.block(m.asphalt, Vector3(hx1, y - 0.4, 1), Vector3(8, y, 9))
	kit.block(m.asphalt, Vector3(hx0, y - 0.4, 1), Vector3(hx1, y, hz0))
	kit.block(m.asphalt, Vector3(hx0, y - 0.4, hz1), Vector3(hx1, y, 9))
	# kerbs and building walls on both sides
	kit.block(m.concrete_dry, Vector3(-14, y, 1), Vector3(8, y + 0.15, 1.8))
	kit.block(m.concrete_dry, Vector3(-14, y, 8.2), Vector3(8, y + 0.15, 9))
	kit.block(m.brick_street, Vector3(-14, y, 0.4), Vector3(8, y + 11, 1))
	kit.block(m.brick_street, Vector3(-14, y, 9), Vector3(8, y + 9, 9.6))
	# windows: mostly dark, one lit
	for wx in [-11.0, -7.0, -1.0, 4.0]:
		for wy in [y + 3.5, y + 6.5]:
			var lit: bool = wx == -7.0 and wy == y + 6.5
			kit.box(m.window if lit else m.black, Vector3(1.0, 1.4, 0.05), _xf(Vector3(wx, wy, 1.02)), false)
			kit.box(m.black, Vector3(1.0, 1.4, 0.05), _xf(Vector3(wx + 1.5, wy - 0.5, 8.98)), false)
	_light(n, Vector3(-7, y + 6.5, 1.6), Color(1.0, 0.7, 0.4), 0.6, 4.0)
	# fences closing the alley
	for fx in [-14.0, 8.0]:
		for i in 9:
			kit.box(m.rust, Vector3(0.05, 2.4, 0.05), _xf(Vector3(fx, y + 1.2, 1 + i * 1.0)), false)
		kit.box(m.rust, Vector3(0.05, 0.05, 8), _xf(Vector3(fx, y + 2.35, 5)), false)
		kit.box(m.rust, Vector3(0.05, 0.05, 8), _xf(Vector3(fx, y + 1.2, 5)), false)
		kit.collider(Vector3(0.2, 3, 8), _xf(Vector3(fx, y + 1.5, 5)))
	# dumpster, bags, a crate
	kit.box(m.green_paint, Vector3(1.9, 1.3, 1.1), _xf(Vector3(1.5, y + 0.65, 7.5)))
	kit.box(m.dark_metal, Vector3(2.0, 0.08, 1.2), _xf(Vector3(1.5, y + 1.35, 7.4), Vector3(-0.25, 0, 0)), false)
	for i in 4:
		var p := Vector3(3.2 + i * 0.4, y + 0.22, 7.9 - (i % 2) * 0.4)
		var s := SphereMesh.new()
		s.radius = 0.3
		s.height = 0.45
		kit.mesh(m.black, s, _xf(p))
	kit.box(m.wood, Vector3(0.8, 0.6, 0.8), _xf(Vector3(-11, y + 0.3, 7.6), Vector3(0, 0.4, 0)))
	# the manhole: rim, the cover pushed aside
	for i in 4:
		var a := i * PI / 2
		kit.box(m.dark_metal, Vector3(1.2, 0.04, 0.1), _xf(MANHOLE + Basis(Vector3.UP, a) * Vector3(0, 0.02, 0.55), Vector3(0, a, 0)), false)
	_cyl(m.dark_metal, 0.42, 0.06, _xf(MANHOLE + Vector3(1.0, 0.04, -0.6), Vector3(0.06, 0, 0.04)), 20)
	# the street lamp over the manhole
	kit.box(m.dark_metal, Vector3(0.14, 5.0, 0.14), _xf(Vector3(-3, y + 2.5, 8.1)))
	kit.box(m.dark_metal, Vector3(0.1, 0.1, 2.9), _xf(Vector3(-3, y + 4.95, 6.7)), false)
	kit.box(m.lamp_warm, Vector3(0.35, 0.1, 0.5), _xf(Vector3(-3, y + 4.85, 5.4)), false)
	# shines straight down the open shaft, so its bottom gets a pool of light
	var spot := SpotLight3D.new()
	spot.position = Vector3(-3, y + 4.7, 5.35)
	spot.rotation = Vector3(-PI / 2, 0, 0)
	spot.spot_angle = 40.0
	spot.spot_range = 13.0
	spot.light_energy = 4.0
	spot.light_color = Color(1.0, 0.68, 0.35)
	spot.shadow_enabled = true
	n.add_child(spot)
	_light(n, Vector3(-3, y + 4.4, 5.6), Color(1.0, 0.68, 0.35), 0.8, 9.0)
	# the shaft: brick walls from the street down to the shaft room's ceiling
	var sb := 2.6
	kit.block(m.brick_dark, Vector3(hx0 - 0.25, sb, hz0 - 0.25), Vector3(hx1 + 0.25, y - 0.4, hz0))
	kit.block(m.brick_dark, Vector3(hx0 - 0.25, sb, hz1), Vector3(hx1 + 0.25, y - 0.4, hz1 + 0.25))
	kit.block(m.brick_dark, Vector3(hx0 - 0.25, sb, hz0), Vector3(hx0, y - 0.4, hz1))
	kit.block(m.brick_dark, Vector3(hx1, sb, hz0), Vector3(hx1 + 0.25, y - 0.4, hz1))
	kit.flush("Street", n)
	_sign(n, "NO PUBLIC ACCESS", Vector3(-6, y + 1.8, 1.03), 0.0, 40, Color(0.6, 0.55, 0.45))

# ---------------------------------------------------------------- tunnels

## A brick sewer tunnel from `origin` along `dir` (horizontal). doors: [u, side (1 right, -1 left)].
## lamps: [u, side, state]. bridges: [u]. start/end: "open", "outflow" or "rubble".
func _tunnel(node_name: String, origin: Vector3, dir: Vector3, length: float, doors: Array, lamps: Array,
		flow: Vector2, bridges: Array, start_cap: String, end_cap: String) -> void:
	var n := _group(node_name)
	var right := dir.cross(Vector3.UP)
	var tb := Basis(dir, Vector3.UP, right)
	var T := Transform3D(tb, origin)
	var L := func(u: float, y: float, v: float) -> Transform3D: return T * Transform3D(Basis(), Vector3(u, y, v))
	var water: Material = m.water_a if flow.x != 0.0 else m.water_b
	for d in doors:
		DOORS.append({"pos": T * Vector3(d[0], 0, d[1] * (HALF_W + WALL_T * 0.5)), "normal": right * d[1]})
	var chunk := 0
	var u0 := 0.0
	while u0 < length - 0.001:
		var u1 := minf(u0 + 4.0, length)
		var seg_len := u1 - u0
		var uc := (u0 + u1) * 0.5
		# base slab, channel floor, walkways
		kit.box(m.concrete, Vector3(seg_len, 0.3, (HALF_W + WALL_T) * 2), L.call(uc, CH_BOTTOM - 0.15, 0.0))
		for s in [-1, 1]:
			var vw: float = (HALF_W + CH_HALF) * 0.5 * s
			kit.box(m.concrete, Vector3(seg_len, -CH_BOTTOM, HALF_W - CH_HALF), L.call(uc, CH_BOTTOM * 0.5, vw))
			# side walls with doorways
			var gaps: Array = []
			for d in doors:
				if d[1] == s:
					gaps.append([d[0] - u0, DOOR_W, DOOR_H])
			var vwall: float = s * (HALF_W + WALL_T * 0.5)
			_wall_run(m.brick, T * Vector3(u0, 0, vwall), T * Vector3(u1, 0, vwall), WALL_T, CH_BOTTOM, WALL_H, gaps)
			# kerb stones along the channel edge
			kit.box(m.concrete_dry, Vector3(seg_len, 0.04, 0.16), L.call(uc, 0.02, s * (CH_HALF + 0.08)), false)
		# vault
		for i in VAULT_FACETS:
			var th := (i + 0.5) * PI / VAULT_FACETS
			var rm := HALF_W + WALL_T * 0.5
			var chord := 2.0 * (HALF_W + WALL_T) * sin(PI / (2.0 * VAULT_FACETS)) + 0.06
			var xf: Transform3D = L.call(uc, WALL_H + rm * sin(th), rm * cos(th)) * Transform3D(Basis(Vector3.RIGHT, PI / 2 - th), Vector3.ZERO)
			kit.box(m.brick, Vector3(seg_len, WALL_T, chord), xf, false)
		# pipe on brackets along the left wall, above the doorways
		var pipe_xf: Transform3D = L.call(uc, 2.25, -HALF_W + 0.2) * Transform3D(Basis(Vector3.BACK, PI / 2), Vector3.ZERO)
		_cyl(m.rust, 0.11, seg_len, pipe_xf, 10)
		var bu := u0 + 1.0
		while bu < u1:
			kit.box(m.dark_metal, Vector3(0.05, 0.05, 0.3), L.call(bu, 2.12, -HALF_W + 0.14), false)
			bu += 2.0
		# a thin cable run on the right wall
		_cyl(m.black, 0.02, seg_len, L.call(uc, 1.95, HALF_W - 0.04) * Transform3D(Basis(Vector3.BACK, PI / 2), Vector3.ZERO), 5)
		# water
		var wm := MeshInstance3D.new()
		wm.name = "Water_%s_%d" % [node_name, chunk]
		var pm := PlaneMesh.new()
		pm.size = Vector2(seg_len, CH_HALF * 2)
		wm.mesh = pm
		wm.material_override = water
		wm.transform = L.call(uc, WATER_Y, 0.0)
		n.add_child(wm)
		# junk on the walkways
		if rng.randf() < 0.55:
			var s := 1 if rng.randf() < 0.5 else -1
			var ju := rng.randf_range(u0 + 0.5, u1 - 0.5)
			var close := false
			for d in doors:
				if absf(d[0] - ju) < 1.2:
					close = true
			if not close:
				_junk(L.call(ju, 0.0, s * rng.randf_range(1.5, 1.9)))
		# lamps in this chunk
		for lp in lamps:
			if lp[0] >= u0 and lp[0] < u1:
				var v: float = lp[1] * (HALF_W - 0.1)
				var fix: Transform3D = L.call(lp[0], 1.95, v)
				_lamp(n, (L.call(lp[0], 1.85, lp[1] * (HALF_W - 0.4)) as Transform3D).origin, fix, Vector3(0.3, 0.18, 0.18),
					m.lamp_warm, Color(1.0, 0.62, 0.32), 1.6, 8.5, lp[2])
				kit.box(m.dark_metal, Vector3(0.36, 0.06, 0.24), L.call(lp[0], 2.07, v), false)
		# footbridges
		for bu2 in bridges:
			if bu2 >= u0 and bu2 < u1:
				kit.box(m.grate, Vector3(1.2, 0.06, CH_HALF * 2 + 0.2), L.call(bu2, -0.03, 0.0))
				for s in [-1, 1]:
					for e in [-0.55, 0.55]:
						kit.box(m.rust, Vector3(0.04, 1.0, 0.04), L.call(bu2 + e, 0.5, s * CH_HALF), false)
					kit.box(m.rust, Vector3(1.2, 0.04, 0.04), L.call(bu2, 1.0, s * CH_HALF), false)
		kit.flush("%s_chunk%d" % [node_name, chunk], n)
		chunk += 1
		u0 = u1
	_tunnel_cap(n, L, 0.0, -1.0, start_cap)
	_tunnel_cap(n, L, length, 1.0, end_cap)
	if dir == Vector3.FORWARD:
		_sign(n, "B-2", (L.call(12.0, 2.28, HALF_W - 0.01) as Transform3D).origin, -PI / 2, 40, Color(0.75, 0.6, 0.2))

func _junk(xf: Transform3D) -> void:
	match rng.randi() % 4:
		0:  # an old tire
			var t := TorusMesh.new()
			t.inner_radius = 0.18
			t.outer_radius = 0.33
			t.rings = 12
			t.ring_segments = 8
			kit.mesh(m.rubber, t, xf * _xf(Vector3(0, 0.08, 0), Vector3(0.1, 0, 0.05)))
		1:  # a broken pallet
			for i in 4:
				kit.box(m.wood, Vector3(0.9, 0.03, 0.12), xf * _xf(Vector3(0, 0.1, -0.4 + i * 0.26), Vector3(0, 0.05 * i, 0.08)), false)
			kit.box(m.wood, Vector3(0.1, 0.1, 1.0), xf * _xf(Vector3(0.35, 0.05, 0)), false)
		2:  # a rusty bucket on its side
			_cyl(m.rust, 0.15, 0.32, xf * _xf(Vector3(0, 0.15, 0), Vector3(PI / 2, 0, 0.6)), 10)
		_:  # a heap of rubbish
			for i in 3:
				var s := SphereMesh.new()
				s.radius = 0.22 - i * 0.04
				s.height = s.radius * 1.2
				kit.mesh(m.black, s, xf * _xf(Vector3(i * 0.2 - 0.2, 0.1, i * 0.1)))

func _tunnel_cap(n: Node3D, L: Callable, u: float, out: float, kind: String) -> void:
	if kind == "open":
		return
	var uc := u + out * WALL_T * 0.5
	var top := WALL_H + HALF_W + WALL_T
	# wall over the whole cross-section, leaving the channel open below 0.3 m
	for s in [-1, 1]:
		var w := HALF_W + WALL_T - CH_HALF
		kit.box(m.brick_dark, Vector3(WALL_T, top - CH_BOTTOM, w), L.call(uc, (top + CH_BOTTOM) * 0.5, s * (CH_HALF + w * 0.5)))
	kit.box(m.brick_dark, Vector3(WALL_T, top - 0.3, CH_HALF * 2), L.call(uc, (top + 0.3) * 0.5, 0.0))
	if kind == "outflow":
		# bars over the outflow, darkness behind
		var bv := -CH_HALF + 0.1
		while bv < CH_HALF:
			kit.box(m.rust, Vector3(0.04, 0.95, 0.04), L.call(uc, -0.15, bv))
			bv += 0.16
		kit.box(m.black, Vector3(0.1, 0.9, CH_HALF * 2), L.call(u + out * 1.5, -0.15, 0.0), false)
		kit.box(m.black, Vector3(1.5, 0.1, CH_HALF * 2), L.call(u + out * 0.9, 0.35, 0.0), false)
		kit.box(m.black, Vector3(1.5, 0.1, CH_HALF * 2), L.call(u + out * 0.9, -0.65, 0.0), false)
	else:
		# a collapse: broken bricks and slabs heaped against the wall, half in the water
		for i in 16:
			var size := Vector3(rng.randf_range(0.4, 1.4), rng.randf_range(0.3, 0.9), rng.randf_range(0.4, 1.3))
			var p := Vector3(u - out * rng.randf_range(0.3, 2.2), rng.randf_range(-0.4, 1.6) * (1.0 - absf(i - 8) / 10.0), rng.randf_range(-2.0, 2.0))
			kit.box(m.brick_dark if i % 3 else m.concrete_dry, size, L.call(p.x, p.y, p.z) * _xf(Vector3.ZERO, Vector3(rng.randf_range(-0.6, 0.6), rng.randf() * TAU, rng.randf_range(-0.6, 0.6))))
	kit.flush(n.name + "_cap%d" % int(u), n)

# ---------------------------------------------------------------- junction

func _junction() -> void:
	var n := _group("Junction")
	var x0 := 39.0
	var x1 := 51.0
	var z0 := -6.0
	var z1 := 6.0
	var top := 6.0
	var floor_y := -1.0
	var t := WALL_T
	kit.block(m.concrete, Vector3(x0 - t, floor_y - 0.3, z0 - t), Vector3(x1 + t, floor_y, z1 + t))
	# ring walkway, split where the two channels come in
	kit.block(m.concrete, Vector3(x0, floor_y, z0), Vector3(40.5, 0, -CH_HALF))
	kit.block(m.concrete, Vector3(x0, floor_y, CH_HALF), Vector3(40.5, 0, z1))
	kit.block(m.concrete, Vector3(x0, floor_y, -CH_HALF), Vector3(40.5, CH_BOTTOM, CH_HALF))
	kit.block(m.concrete, Vector3(49.5, floor_y, z0), Vector3(x1, 0, z1))
	kit.block(m.concrete, Vector3(40.5, floor_y, 4.5), Vector3(49.5, 0, z1))
	kit.block(m.concrete, Vector3(40.5, floor_y, z0), Vector3(45 - CH_HALF, 0, -4.5))
	kit.block(m.concrete, Vector3(45 + CH_HALF, floor_y, z0), Vector3(49.5, 0, -4.5))
	kit.block(m.concrete, Vector3(45 - CH_HALF, floor_y, z0), Vector3(45 + CH_HALF, CH_BOTTOM, -4.5))
	# grates over the channel mouths
	kit.block(m.grate, Vector3(x0, -0.06, -CH_HALF - 0.1), Vector3(40.5, 0, CH_HALF + 0.1))
	kit.block(m.grate, Vector3(45 - CH_HALF - 0.1, -0.06, z0), Vector3(45 + CH_HALF + 0.1, 0, -4.5))
	# railing round the basin
	var rail := func(a: Vector3, b: Vector3) -> void:
		var d := b - a
		var c := (a + b) * 0.5
		kit.box(m.rust, Vector3(absf(d.x) + 0.05, 0.05, absf(d.z) + 0.05), _xf(c + Vector3(0, 1.0, 0)), false)
		kit.box(m.rust, Vector3(absf(d.x) + 0.05, 0.04, absf(d.z) + 0.05), _xf(c + Vector3(0, 0.5, 0)), false)
		kit.collider(Vector3(absf(d.x) + 0.05, 1.05, absf(d.z) + 0.05), _xf(c + Vector3(0, 0.52, 0)))
		var steps := int(d.length() / 1.5)
		for i in steps + 1:
			kit.box(m.rust, Vector3(0.05, 1.0, 0.05), _xf(a + d * (float(i) / steps) + Vector3(0, 0.5, 0)), false)
	rail.call(Vector3(40.6, 0, -4.4), Vector3(40.6, 0, 4.4))
	rail.call(Vector3(49.4, 0, -4.4), Vector3(49.4, 0, 4.4))
	rail.call(Vector3(40.6, 0, 4.4), Vector3(49.4, 0, 4.4))
	rail.call(Vector3(40.6, 0, -4.4), Vector3(49.4, 0, -4.4))
	# pillars standing in the basin
	for p in [Vector3(43, 0, -2), Vector3(47, 0, -2), Vector3(43, 0, 2), Vector3(47, 0, 2)]:
		kit.block(m.brick, Vector3(p.x - 0.35, floor_y, p.z - 0.35), Vector3(p.x + 0.35, top, p.z + 0.35))
	# walls: arched openings where the tunnels come in
	_arched_wall(Vector3(x0 - t * 0.5, 0, 0), Vector3(0, 0, 1), z0 - t, z1 + t, floor_y - 0.3, top)
	_arched_wall(Vector3(45, 0, z0 - t * 0.5), Vector3(1, 0, 0), x0 - t - 45, x1 + t - 45, floor_y - 0.3, top)
	_wall_run(m.brick, Vector3(x1 + t * 0.5, 0, z0 - t), Vector3(x1 + t * 0.5, 0, z1 + t), t, floor_y - 0.3, top)
	_wall_run(m.brick, Vector3(x0 - t, 0, z1 + t * 0.5), Vector3(x1 + t, 0, z1 + t * 0.5), t, floor_y - 0.3, top)
	kit.block(m.concrete_dry, Vector3(x0 - t, top, z0 - t), Vector3(x1 + t, top + t, z1 + t))
	# an outlet pipe in the east wall dribbling into the basin
	_cyl(m.rust, 0.3, 0.8, _xf(Vector3(50.7, 1.0, 0), Vector3(0, 0, PI / 2)), 14)
	_cyl(m.black, 0.25, 0.05, _xf(Vector3(50.29, 1.0, 0), Vector3(0, 0, PI / 2)), 14)
	# water
	for w in [[Rect2(40.5, -4.5, 9, 9), -0.45, m.water_pool], [Rect2(x0, -CH_HALF, 1.5, CH_HALF * 2), WATER_Y, m.water_a],
			[Rect2(45 - CH_HALF, z0, CH_HALF * 2, 1.5), WATER_Y, m.water_b]]:
		var r: Rect2 = w[0]
		var wm := MeshInstance3D.new()
		wm.name = "Water_J%d" % n.get_child_count()
		var pm := PlaneMesh.new()
		pm.size = r.size
		wm.mesh = pm
		wm.material_override = w[2]
		wm.position = Vector3(r.get_center().x, w[1], r.get_center().y)
		n.add_child(wm)
	_lamp(n, Vector3(45, 3.2, 5.4), _xf(Vector3(45, 3.4, 6.0)), Vector3(0.5, 0.25, 0.2), m.lamp_warm, Color(1.0, 0.6, 0.3), 2.2, 11.0, "shadow")
	_lamp(n, Vector3(50.4, 3.0, -3.5), _xf(Vector3(50.9, 3.2, -3.5)), Vector3(0.2, 0.25, 0.5), m.lamp_warm, Color(1.0, 0.6, 0.3), 1.6, 8.0, "flicker")
	kit.flush("Junction", n)
	_sign(n, "OVERFLOW 3", Vector3(50.84, 2.4, 1.6), -PI / 2, 56, Color(0.6, 0.6, 0.55))

## A flat wall with a tunnel-shaped opening. centre: middle of the opening at floor level on the
## wall's centre line; along: the wall's direction; lo/hi: wall ends as distances along it.
func _arched_wall(centre: Vector3, along: Vector3, lo: float, hi: float, y0: float, y1: float) -> void:
	var t := WALL_T
	var basis := Basis(along, Vector3.UP, along.cross(Vector3.UP))
	var piece := func(a: float, b: float, ya: float, yb: float) -> void:
		if b - a < 0.001 or yb - ya < 0.001:
			return
		kit.box(m.brick, Vector3(b - a, yb - ya, t), Transform3D(basis, centre + along * ((a + b) * 0.5) + Vector3.UP * ((ya + yb) * 0.5)))
	piece.call(lo, -HALF_W, y0, y1)
	piece.call(HALF_W, hi, y0, y1)
	# below the opening: walkway level beside the channel, channel floor in the middle
	piece.call(-HALF_W, -CH_HALF, y0, 0.0)
	piece.call(CH_HALF, HALF_W, y0, 0.0)
	piece.call(-CH_HALF, CH_HALF, y0, CH_BOTTOM)
	# above it: stepped to follow the vault
	var slices := 11
	for i in slices:
		var a := -HALF_W + i * (2.0 * HALF_W / slices)
		var b := a + 2.0 * HALF_W / slices
		var r := maxf(absf(a), absf(b))
		var h := WALL_H + sqrt(maxf(0.0, HALF_W * HALF_W - r * r))
		piece.call(a, b, h, y1)

# ---------------------------------------------------------------- side rooms

func _shaft_room() -> void:
	var hole := Rect2(MANHOLE.x - 0.5, MANHOLE.z - 0.5, 1.0, 1.0)
	var n := _room("ShaftRoom", Vector2(-4.4, 2.8), Vector2(-1.6, 5.8), 2.6, m.concrete, m.brick_dark, m.concrete_dry, [["n", -3.0]], hole)
	# ladder on the south wall, from the floor up through the shaft to the street
	var z := MANHOLE.z + 0.5 - 0.08
	for s in [-1, 1]:
		kit.box(m.rust, Vector3(0.05, STREET_Y + 0.9, 0.05), _xf(Vector3(MANHOLE.x + s * 0.25, (STREET_Y + 0.9) * 0.5, z)), false)
	var ry := 0.3
	while ry < STREET_Y + 0.8:
		kit.box(m.rust, Vector3(0.5, 0.035, 0.035), _xf(Vector3(MANHOLE.x, ry, z)), false)
		ry += 0.3
	var area := Area3D.new()
	area.name = "Ladder"
	area.add_to_group("ladders")
	area.collision_layer = BodyRig.LAYER_WORLD
	area.collision_mask = 0
	area.monitoring = false
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.8, STREET_Y + 0.8, 0.6)
	cs.shape = shape
	cs.position = Vector3(MANHOLE.x, (STREET_Y + 0.8) * 0.5, MANHOLE.z + 0.2)
	area.add_child(cs)
	n.add_child(area)
	# wet rubbish fallen down the shaft
	_papers(Rect2(-3.8, 3.3, 1.6, 1.8), 5)
	_junk(_xf(Vector3(-3.9, 0, 3.4)))
	kit.flush("ShaftRoom", n)
	_sign(n, "S-14", Vector3(-1.62, 1.6, 4.0), -PI / 2, 48, Color(0.65, 0.6, 0.5))

func _closet(node_name: String, lo: Vector2, hi: Vector2, side: String, at: float) -> void:
	var n := _room(node_name, lo, hi, 2.4, m.concrete, m.brick_dark, m.concrete_dry, [[side, at]])
	var c := (lo + hi) * 0.5
	var far := Vector3(c.x, 0, hi.y - 0.3) if side == "n" else Vector3(lo.x + 0.3, 0, c.y)
	_shelf(far, Vector3(1.8, 1.8, 0.4), 0.0 if side == "n" else PI / 2, 4, 0.45)
	_cyl(m.rust, 0.16, 0.34, _xf(Vector3(c.x + 0.5, 0.17, c.y - 0.3)), 10)
	_cyl(m.rust, 0.16, 0.34, _xf(Vector3(c.x + 0.4, 0.17, c.y + 0.1), Vector3(PI / 2, 0.5, 0)), 10)
	kit.flush(node_name, n)

func _maintenance() -> void:
	var n := _room("Maintenance", Vector2(19, -8), Vector2(25, -2.8), 3.0, m.concrete, m.brick_dark, m.concrete_dry, [["s", 22.0]])
	# pumps, valves, an electrical cabinet, pipes into the floor
	for px in [20.2, 23.8]:
		kit.box(m.green_paint, Vector3(1.4, 1.0, 1.0), _xf(Vector3(px, 0.5, -6.6)))
		_cyl(m.green_paint, 0.35, 1.2, _xf(Vector3(px, 1.3, -6.6)), 14)
		_cyl(m.rust, 0.15, 3.0, _xf(Vector3(px, 1.5, -7.6)), 10)
		_cyl(m.rust, 0.22, 0.04, _xf(Vector3(px + 0.75, 0.9, -6.6), Vector3(0, 0, PI / 2)), 16)
	kit.box(m.cabinet, Vector3(1.2, 2.0, 0.4), _xf(Vector3(24.6, 1.0, -4.5), Vector3(0, -PI / 2, 0)))
	kit.box(m.black, Vector3(0.02, 1.7, 1.0), _xf(Vector3(24.38, 1.0, -4.5)), false)
	_table(m.wood, m.dark_metal, Vector3(19.7, 0, -4.2), Vector3(1.2, 0.85, 0.6), PI / 2)
	_papers(Rect2(19.4, -4.6, 0.6, 0.8), 3, 0.86)
	_stool(Vector3(20.5, 0, -3.8), true)
	_lamp(n, Vector3(22, 2.6, -5.4), _xf(Vector3(22, 2.95, -5.4)), Vector3(0.18, 0.1, 0.18), m.lamp_warm, Color(1.0, 0.7, 0.4), 1.4, 7.0, "flicker")
	kit.flush("Maintenance", n)
	_sign(n, "PUMP ROOM 2", Vector3(24.38, 2.3, -4.5), -PI / 2, 40, Color(0.7, 0.7, 0.65))

# ---------------------------------------------------------------- the facility

func _fluorescent(n: Node3D, x: float, z: float, h: float, state: String, along_x := true) -> void:
	var size := Vector3(1.2, 0.06, 0.25) if along_x else Vector3(0.25, 0.06, 1.2)
	_lamp(n, Vector3(x, h - 0.45, z), _xf(Vector3(x, h - 0.04, z)), size, m.lamp_cool, Color(0.82, 0.92, 1.0), 1.15, 6.0, state)

func _emergency(n: Node3D, pos: Vector3, yaw: float) -> void:
	kit.box(m.lamp_red, Vector3(0.25, 0.12, 0.08), _xf(pos, Vector3(0, yaw, 0)), false)
	var out := Basis(Vector3.UP, yaw) * Vector3(0, 0, 0.4)
	_light(n, pos + out - Vector3(0, 0.1, 0), Color(1.0, 0.1, 0.05), 0.9, 5.0)

func _facility() -> void:
	# service passage: rough concrete, a checkpoint desk
	var p := _room("ServicePassage", Vector2(47.8, -19.5), Vector2(55.7, -16.5), 2.8, m.concrete, m.concrete_dry, m.concrete_dry, [["w", -18.0], ["e", -18.0]])
	# a yellow steel frame round the doorway from the tunnel
	for s in [-1, 1]:
		kit.box(m.yellow, Vector3(0.12, DOOR_H + 0.12, 0.12), _xf(Vector3(47.12, (DOOR_H + 0.12) * 0.5, -18 + s * (DOOR_W * 0.5 + 0.06))), false)
	kit.box(m.yellow, Vector3(0.12, 0.12, DOOR_W + 0.24), _xf(Vector3(47.12, DOOR_H + 0.06, -18)), false)
	_table(m.cabinet, m.dark_metal, Vector3(52.5, 0, -19.0), Vector3(1.6, 1.0, 0.6))
	kit.box(m.glass, Vector3(1.6, 0.8, 0.03), _xf(Vector3(52.5, 1.4, -18.72)), false)
	kit.box(m.black, Vector3(0.4, 0.3, 0.05), _xf(Vector3(52.2, 1.17, -19.1), Vector3(-0.3, 0, 0)), false)
	_stool(Vector3(52.8, 0, -19.3), true)
	_papers(Rect2(50, -18.8, 4, 1.8), 8)
	_lamp(p, Vector3(49.5, 2.4, -18), _xf(Vector3(49.5, 2.72, -18)), Vector3(0.12, 0.12, 0.12), m.lamp_warm, Color(1.0, 0.75, 0.5), 1.1, 6.0, "flicker")
	kit.flush("ServicePassage", p)
	_sign(p, "SUBLEVEL B-2  //  AUTHORIZED PERSONNEL ONLY", Vector3(51.5, 2.2, -16.52), PI, 36, Color(0.75, 0.6, 0.2))

	# tiled corridor
	var c := _room("Corridor", Vector2(56.3, -19.5), Vector2(74, -16.5), 3.0, m.tiles_floor, m.tiles_wall, m.concrete_dry,
		[["w", -18.0], ["n", 59.0], ["s", 60.0], ["s", 69.0], ["e", -18.0]])
	_fluorescent(c, 58.5, -18, 3.0, "on")
	_fluorescent(c, 64.5, -18, 3.0, "flicker")
	_fluorescent(c, 70.5, -18, 3.0, "dead")
	_emergency(c, Vector3(66.0, 2.5, -19.45), 0.0)
	_papers(Rect2(57, -19.3, 16, 2.6), 14)
	kit.box(m.cabinet, Vector3(0.9, 0.9, 0.5), _xf(Vector3(66.5, 0.45, -16.9), Vector3(0, 0.0, 0)))
	kit.box(m.cabinet, Vector3(0.5, 1.9, 0.9), _xf(Vector3(72.6, 0.25, -17.6), Vector3(0, 0.3, PI / 2 - 0.12)))  # a fallen locker
	kit.box(m.stain, Vector3(1.4, 0.004, 0.7), _xf(Vector3(62.5, 0.003, -17.4), Vector3(0, 0.3, 0)), false)
	kit.flush("Corridor", c)
	_sign(c, "LAB 1", Vector3(59.0, 2.35, -19.48), 0.0, 40)
	_sign(c, "LAB 2", Vector3(60.0, 2.35, -16.52), PI, 40)
	_sign(c, "STORAGE", Vector3(69.0, 2.35, -16.52), PI, 40)
	_sign(c, "LAB 3 - CONTAINMENT", Vector3(73.98, 2.5, -18.0), -PI / 2, 40, Color(0.8, 0.3, 0.25))

	_lab_chemistry()
	_lab_computers()
	_storage()
	_lab_specimens()

func _lab_chemistry() -> void:
	var n := _room("Lab1_Chemistry", Vector2(54, -29), Vector2(66, -20.1), 3.2, m.tiles_floor, m.tiles_wall, m.concrete_dry, [["s", 59.0]])
	for bz in [-23.5, -26.5]:
		kit.box(m.cabinet, Vector3(7.0, 0.9, 1.0), _xf(Vector3(60, 0.45, bz)))
		kit.box(m.lab_bench, Vector3(7.2, 0.05, 1.1), _xf(Vector3(60, 0.92, bz)), false)
		for i in 7:
			var bx := 57.0 + i * 1.0 + rng.randf_range(-0.3, 0.3)
			if rng.randf() < 0.55:
				var h := rng.randf_range(0.12, 0.3)
				if rng.randf() < 0.35:  # tipped over
					_cyl(m.glass, 0.05, h, _xf(Vector3(bx, 0.99, bz + rng.randf_range(-0.3, 0.3)), Vector3(PI / 2, rng.randf() * TAU, 0)), 8)
				else:
					_cyl(m.glass, 0.05, h, _xf(Vector3(bx, 0.95 + h * 0.5, bz + rng.randf_range(-0.3, 0.3))), 8)
		_stool(Vector3(58.0, 0, bz + 0.9), rng.randf() < 0.5)
		_stool(Vector3(62.5, 0, bz + 0.9), true)
	# cabinets along the north wall, one fallen on its face
	for i in 5:
		var cx := 55.0 + i * 1.1
		kit.box(m.cabinet, Vector3(1.0, 2.0, 0.5), _xf(Vector3(cx, 1.0, -28.7)))
		kit.box(m.glass, Vector3(0.9, 1.0, 0.02), _xf(Vector3(cx, 1.4, -28.44)), false)
	kit.box(m.cabinet, Vector3(1.0, 0.5, 2.0), _xf(Vector3(62.5, 0.25, -27.6), Vector3(0, 0.2, 0)))
	# fume hood in the corner
	kit.box(m.white, Vector3(1.8, 2.2, 0.9), _xf(Vector3(64.9, 1.1, -24.0), Vector3(0, -PI / 2, 0)))
	kit.box(m.black, Vector3(0.02, 0.8, 1.6), _xf(Vector3(64.43, 1.35, -24.0)), false)
	_papers(Rect2(55, -28, 10, 7), 22)
	kit.box(m.stain, Vector3(1.8, 0.004, 1.1), _xf(Vector3(57.5, 0.003, -21.4), Vector3(0, 1.1, 0)), false)
	_fluorescent(n, 59, -26, 3.2, "on")
	_fluorescent(n, 63, -26, 3.2, "dead")
	_emergency(n, Vector3(65.95, 2.6, -27.0), -PI / 2)
	kit.flush("Lab1", n)

func _lab_computers() -> void:
	var n := _room("Lab2_Control", Vector2(56.5, -15.9), Vector2(64, -8), 3.0, m.tiles_floor, m.tiles_wall, m.concrete_dry, [["n", 60.0]])
	var lit := 0
	for row in 2:
		for i in 3:
			var c := Vector3(57.8 + i * 2.2, 0, -13.6 + row * 2.8)
			_table(m.lab_bench, m.dark_metal, c, Vector3(1.6, 0.76, 0.8))
			var on := row == 1 and i == 0
			kit.box(m.dark_metal, Vector3(0.55, 0.38, 0.06), _xf(c + Vector3(0, 1.0, -0.2)), false)
			kit.box(m.screen if on else m.black, Vector3(0.5, 0.32, 0.01), _xf(c + Vector3(0, 1.0, -0.165)), false)
			kit.box(m.dark_metal, Vector3(0.45, 0.02, 0.15), _xf(c + Vector3(0, 0.77, 0.15)), false)
			if on:
				_light(n, c + Vector3(0, 1.0, 0.3), Color(0.3, 1.0, 0.5), 0.5, 2.8)
				lit += 1
			_stool(c + Vector3(rng.randf_range(-0.4, 0.4), 0, 0.8), rng.randf() < 0.4)
	# server rack with two status lights
	kit.box(m.black, Vector3(0.8, 2.0, 1.0), _xf(Vector3(63.5, 1.0, -9.0)))
	kit.box(m.lamp_red, Vector3(0.03, 0.03, 0.01), _xf(Vector3(63.3, 1.6, -9.51)), false)
	kit.box(m.screen, Vector3(0.03, 0.03, 0.01), _xf(Vector3(63.4, 1.6, -9.51)), false)
	_papers(Rect2(57, -15.5, 6.5, 7), 18)
	_fluorescent(n, 60.25, -11, 3.0, "flicker")
	kit.flush("Lab2", n)

func _storage() -> void:
	var n := _room("Storage", Vector2(64.6, -15.9), Vector2(72, -11), 2.8, m.concrete_dry, m.concrete_dry, m.concrete_dry, [["n", 69.0]])
	_shelf(Vector3(66.2, 0, -11.4), Vector3(2.6, 2.2, 0.6), 0.0)
	_shelf(Vector3(70.4, 0, -11.4), Vector3(2.6, 2.2, 0.6), 0.0)
	_shelf(Vector3(65.0, 0, -14.0), Vector3(2.2, 2.2, 0.6), PI / 2, 4, 0.3)
	for i in 3:
		_cyl(m.yellow, 0.3, 0.9, _xf(Vector3(71.3 - i * 0.65, 0.45, -15.3)), 14)
	_cyl(m.yellow, 0.3, 0.9, _xf(Vector3(68.8, 0.3, -14.6), Vector3(PI / 2, 0.7, 0)), 14)
	kit.box(m.stain, Vector3(1.2, 0.004, 0.9), _xf(Vector3(68.2, 0.003, -14.8), Vector3(0, 0.5, 0)), false)
	_emergency(n, Vector3(69.0, 2.3, -11.05), PI)
	kit.flush("Storage", n)

func _lab_specimens() -> void:
	var n := _room("Lab3_Containment", Vector2(74.6, -27), Vector2(88, -9), 4.5, m.tiles_floor, m.tiles_wall, m.concrete_dry, [["w", -18.0]])
	# specimen tanks: glass cylinders of murky green liquid, one smashed
	var tanks := [Vector3(80, 0, -24), Vector3(83, 0, -24), Vector3(86, 0, -24), Vector3(80, 0, -12), Vector3(83, 0, -12), Vector3(86, 0, -12)]
	for i in tanks.size():
		var tp: Vector3 = tanks[i]
		_cyl(m.dark_metal, 0.75, 0.4, _xf(tp + Vector3(0, 0.2, 0)), 16)
		_cyl(m.dark_metal, 0.75, 0.3, _xf(tp + Vector3(0, 3.05, 0)), 16)
		kit.collider(Vector3(1.4, 3.2, 1.4), _xf(tp + Vector3(0, 1.6, 0)))
		if i == 4:
			for k in 7:  # shards
				var a := rng.randf() * TAU
				kit.box(m.glass, Vector3(rng.randf_range(0.15, 0.4), 0.01, rng.randf_range(0.1, 0.3)), _xf(tp + Vector3(cos(a), 0.01, sin(a)) * rng.randf_range(0.8, 2.0), Vector3(0, a, 0)), false)
			_cyl(m.glass, 0.68, 0.5, _xf(tp + Vector3(0, 0.65, 0)), 16)
			_cyl(m.specimen, 1.6, 0.004, _xf(tp + Vector3(0.6, 0.003, 0.5)), 18)
			continue
		_cyl(m.glass, 0.68, 2.5, _xf(tp + Vector3(0, 1.65, 0)), 16)
		_cyl(m.specimen, 0.62, 1.9 - (i % 3) * 0.35, _xf(tp + Vector3(0, 0.4 + (1.9 - (i % 3) * 0.35) * 0.5, 0)), 14)
	_light(n, Vector3(83, 1.5, -24), Color(0.35, 1.0, 0.5), 0.7, 5.0)
	_light(n, Vector3(81.5, 1.5, -12), Color(0.35, 1.0, 0.5), 0.6, 5.0)
	# operating table under a lamp, straps, a tray
	kit.box(m.steel, Vector3(2.0, 0.08, 0.8), _xf(Vector3(80, 0.95, -18)))
	_cyl(m.steel, 0.12, 0.9, _xf(Vector3(80, 0.45, -18)), 10)
	for sx in [-0.5, 0.3]:
		kit.box(m.rubber, Vector3(0.08, 0.02, 0.86), _xf(Vector3(80 + sx, 1.0, -18)), false)
	_table(m.steel, m.steel, Vector3(81.6, 0, -17.2), Vector3(0.6, 0.9, 0.4))
	kit.box(m.stain, Vector3(1.6, 0.004, 1.2), _xf(Vector3(79.6, 0.003, -17.6), Vector3(0, 0.4, 0)), false)
	kit.box(m.dark_metal, Vector3(0.8, 0.12, 0.8), _xf(Vector3(80, 3.2, -18)), false)
	kit.box(m.dark_metal, Vector3(0.05, 1.25, 0.05), _xf(Vector3(80, 3.85, -18)), false)
	kit.box(m.lamp_cool, Vector3(0.6, 0.02, 0.6), _xf(Vector3(80, 3.13, -18)), false)
	var spot := SpotLight3D.new()
	spot.position = Vector3(80, 3.1, -18)
	spot.rotation = Vector3(-PI / 2, 0, 0)
	spot.spot_angle = 35.0
	spot.spot_range = 6.0
	spot.light_energy = 2.5
	spot.light_color = Color(0.85, 0.95, 1.0)
	spot.shadow_enabled = true
	n.add_child(spot)
	# cages along the east wall, one door hanging open
	for i in 3:
		var cz := -21.5 + i * 2.0
		var cx := 87.2
		for k in 9:
			kit.box(m.steel, Vector3(0.03, 1.6, 0.03), _xf(Vector3(cx - 1.2, 0.8, cz - 0.8 + k * 0.2)), false)
		kit.box(m.steel, Vector3(1.6, 0.04, 1.8), _xf(Vector3(cx - 0.4, 1.6, cz)), false)
		kit.box(m.steel, Vector3(1.6, 0.04, 1.8), _xf(Vector3(cx - 0.4, 0.02, cz)), false)
		kit.collider(Vector3(1.6, 1.6, 1.8), _xf(Vector3(cx - 0.4, 0.8, cz)))
	_papers(Rect2(75.5, -26, 11, 16), 16)
	_fluorescent(n, 81, -14, 4.5, "flicker", false)
	_fluorescent(n, 81, -22, 4.5, "dead", false)
	_emergency(n, Vector3(87.95, 3.0, -11.0), -PI / 2)
	kit.flush("Lab3", n)
