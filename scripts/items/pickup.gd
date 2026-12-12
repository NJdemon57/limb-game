class_name Pickup
extends RigidBody3D
## An item lying in the world. Falls and can be pushed like debris.

var item: ItemData

## Collider sizes. Stick, knife, sword lie along Z; the bow stands along Y. Guns: GunData.
const SHAPES := {"stick": Vector3(0.15, 0.15, 1.0), "knife": Vector3(0.1, 0.06, 0.32), "sword": Vector3(0.22, 0.08, 0.95)}

static func spawn(parent: Node, data: ItemData, pos: Vector3) -> Pickup:
	var p := Pickup.new()
	p.item = data
	p.name = "Pickup_" + data.id
	p.collision_layer = BodyRig.LAYER_DEBRIS
	p.collision_mask = BodyRig.LAYER_WORLD | BodyRig.LAYER_DEBRIS | BodyRig.LAYER_CHARACTERS
	p.mass = 0.5
	p.add_to_group("pickups")
	p.add_child(make_visual(data))
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	var gun := GunData.by_id(data.id)
	shape.size = gun.pickup_size if gun else SHAPES.get(data.id, Vector3(0.15, 1.0, 0.3))
	cs.shape = shape
	p.add_child(cs)
	parent.add_child(p)
	p.global_position = pos
	return p

## Mesh used both on the floor and in the hand. Stick, knife and sword lie along Z; bow stands along Y.
static func make_visual(data: ItemData) -> Node3D:
	var root := Node3D.new()
	root.name = "Visual"
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.55, 0.38, 0.2) if data.id == "stick" else Color(0.35, 0.22, 0.12)
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.72, 0.74, 0.78)
	steel.metallic = 0.6
	steel.roughness = 0.35
	var grip := StandardMaterial3D.new()
	grip.albedo_color = Color(0.15, 0.12, 0.1)
	var parts := []  # [size, position, material]
	if data.id == "stick":
		parts.append([Vector3(0.1, 0.1, 1.0), Vector3.ZERO])
	elif data.id == "knife":
		parts.append([Vector3(0.05, 0.02, 0.2), Vector3(0, 0, -0.05), steel])
		parts.append([Vector3(0.05, 0.04, 0.11), Vector3(0, 0, 0.1), grip])
	elif data.id == "sword":
		parts.append([Vector3(0.07, 0.02, 0.68), Vector3(0, 0, -0.14), steel])
		parts.append([Vector3(0.22, 0.04, 0.04), Vector3(0, 0, 0.22), grip])
		parts.append([Vector3(0.05, 0.05, 0.2), Vector3(0, 0, 0.34), grip])
	elif GunData.is_gun(data.id):
		var g := GunData.by_id(data.id)
		var metal := StandardMaterial3D.new()
		metal.albedo_color = Color(0.13, 0.14, 0.15)
		metal.metallic = 0.5
		metal.roughness = 0.5
		var glow := StandardMaterial3D.new()
		glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		glow.albedo_color = Color(0.55, 1.0, 0.45)
		var polymer := StandardMaterial3D.new()
		polymer.albedo_color = Color(0.09, 0.09, 0.1)
		polymer.roughness = 0.85
		var rubber := StandardMaterial3D.new()
		rubber.albedo_color = Color(0.05, 0.05, 0.05)
		rubber.roughness = 1.0
		var mats := {"gun": metal, "polymer": polymer, "rubber": rubber, "grip": grip, "wood": wood, "steel": steel, "glow": glow}
		for pr in g.parts:
			parts.append([pr[0], pr[1], mats.get(pr[2], metal), pr[3] if pr.size() > 3 else Vector3.ZERO])
		# marked points the Gun component and the aiming use
		for mark in [["Muzzle", g.muzzle], ["SightRear", g.sight_rear], ["SightFront", g.sight_front], ["Grip", g.grip]]:
			var m := Marker3D.new()
			m.name = mark[0]
			m.position = mark[1]
			root.add_child(m)
	else:
		parts.append([Vector3(0.08, 0.45, 0.08), Vector3(0, 0.27, -0.08)])
		parts.append([Vector3(0.08, 0.2, 0.08), Vector3(0, 0, -0.14)])
		parts.append([Vector3(0.08, 0.45, 0.08), Vector3(0, -0.27, -0.08)])
		parts.append([Vector3(0.02, 0.95, 0.02), Vector3(0, 0, 0.0)])
	for pr in parts:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = pr[0]
		mi.mesh = bm
		mi.position = pr[1]
		mi.material_override = pr[2] if pr.size() > 2 else wood
		if pr.size() > 3:
			mi.rotation = pr[3]
		root.add_child(mi)
	return root
