class_name Pickup
extends RigidBody3D
## An item lying in the world. Falls and can be pushed like debris.

var item: ItemData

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
	shape.size = Vector3(0.15, 0.15, 1.0) if data.id == "stick" else Vector3(0.15, 1.0, 0.3)
	cs.shape = shape
	p.add_child(cs)
	parent.add_child(p)
	p.global_position = pos
	return p

## Mesh used both on the floor and in the hand. Stick lies along Z; bow stands along Y.
static func make_visual(data: ItemData) -> Node3D:
	var root := Node3D.new()
	root.name = "Visual"
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.55, 0.38, 0.2) if data.id == "stick" else Color(0.35, 0.22, 0.12)
	var parts := []
	if data.id == "stick":
		parts.append([Vector3(0.1, 0.1, 1.0), Vector3.ZERO])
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
		mi.material_override = wood
		root.add_child(mi)
	return root
