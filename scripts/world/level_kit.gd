class_name LevelKit
extends RefCounted
## Collects level geometry and turns it into few nodes: every box/mesh added goes into one merged
## mesh per material, until flush() turns the batch into MeshInstance3Ds (one "chunk").
## Collision boxes all go into one StaticBody3D on the world layer.
## Chunks keep the per-object light count low in the compatibility renderer.

var parent: Node3D
var body: StaticBody3D
var _tools := {}  # Material -> SurfaceTool

func _init(p: Node3D) -> void:
	parent = p
	body = StaticBody3D.new()
	body.name = "LevelCollision"
	body.collision_layer = BodyRig.LAYER_WORLD
	body.collision_mask = 0
	parent.add_child(body)

## A box of `size` placed by `xf` (its centre). Collides unless told not to.
func box(mat: Material, size: Vector3, xf: Transform3D, collide := true) -> void:
	var bm := BoxMesh.new()
	bm.size = size
	mesh(mat, bm, xf)
	if collide:
		collider(size, xf)

## Axis-aligned box from its min and max corners.
func block(mat: Material, a: Vector3, b: Vector3, collide := true) -> void:
	var lo := a.min(b)
	var hi := a.max(b)
	box(mat, hi - lo, Transform3D(Basis(), (lo + hi) * 0.5), collide)

func mesh(mat: Material, m: Mesh, xf: Transform3D) -> void:
	var st: SurfaceTool = _tools.get(mat)
	if st == null:
		st = SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_tools[mat] = st
	st.append_from(m, 0, xf)

func collider(size: Vector3, xf: Transform3D) -> void:
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	cs.transform = xf
	body.add_child(cs)

## Turns everything added since the last flush into MeshInstance3Ds under `into` (default: parent).
func flush(chunk_name: String, into: Node3D = null) -> void:
	var target := into if into else parent
	var i := 0
	for mat: Material in _tools:
		var mi := MeshInstance3D.new()
		mi.name = "%s_%d" % [chunk_name, i]
		mi.mesh = _tools[mat].commit()
		mi.material_override = mat
		target.add_child(mi)
		i += 1
	_tools.clear()
