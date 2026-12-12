class_name RoomBuilder
extends RefCounted
## Builds the grey-box test room in code: floor, walls, crates, a ramp, dim lights and fog.

static func _box(parent: Node3D, size: Vector3, pos: Vector3, color: Color, rot := Vector3.ZERO) -> StaticBody3D:
	var sb := StaticBody3D.new()
	sb.collision_layer = BodyRig.LAYER_WORLD
	sb.collision_mask = 0
	sb.position = pos
	sb.rotation = rot
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = BodyRig._make_material(color)
	sb.add_child(mi)
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	sb.add_child(cs)
	parent.add_child(sb)
	return sb

static func build(parent: Node3D) -> void:
	var grey := Color(0.32, 0.33, 0.35)
	var wall := Color(0.25, 0.26, 0.28)
	_box(parent, Vector3(20, 1, 20), Vector3(0, -0.5, 0), grey)
	_box(parent, Vector3(20, 4, 0.5), Vector3(0, 2, -10), wall)
	_box(parent, Vector3(20, 4, 0.5), Vector3(0, 2, 10), wall)
	_box(parent, Vector3(0.5, 4, 20), Vector3(-10, 2, 0), wall)
	_box(parent, Vector3(0.5, 4, 20), Vector3(10, 2, 0), wall)
	var crate := Color(0.45, 0.36, 0.25)
	_box(parent, Vector3(1.2, 1.2, 1.2), Vector3(-5, 0.6, -3), crate)
	_box(parent, Vector3(1.2, 1.2, 1.2), Vector3(-6.3, 0.6, -3), crate)
	_box(parent, Vector3(1.0, 1.0, 1.0), Vector3(-5.6, 1.7, -3), crate)
	_box(parent, Vector3(1.6, 0.8, 1.0), Vector3(6, 0.4, 5), crate)
	# 18° ramp whose top surface runs from the floor (z -2.88) to the platform's edge
	# (z -7.5, y 1.5) with no lip; its low end is sunk 0.3 m into the floor
	_box(parent, Vector3(3, 0.3, 5.15), Vector3(6, 0.561, -5.094), grey, Vector3(deg_to_rad(18), 0, 0))
	_box(parent, Vector3(3, 1.5, 2), Vector3(6, 0.75, -8.5), grey)

	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-60), deg_to_rad(30), 0)
	sun.light_energy = 0.35
	sun.light_color = Color(0.7, 0.75, 0.9)
	sun.shadow_enabled = true
	parent.add_child(sun)
	for p in [Vector3(-4, 3.2, 3), Vector3(5, 3.2, -2), Vector3(0, 3.2, -7)]:
		var o := OmniLight3D.new()
		o.position = p
		o.omni_range = 9.0
		o.light_energy = 1.3
		o.light_color = Color(1.0, 0.82, 0.6)
		o.shadow_enabled = true
		parent.add_child(o)

	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.03, 0.03, 0.04)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.25, 0.28, 0.35)
	env.ambient_light_energy = 0.6
	env.fog_enabled = true
	env.fog_light_color = Color(0.08, 0.09, 0.11)
	env.fog_density = 0.04
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	parent.add_child(we)
