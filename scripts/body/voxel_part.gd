class_name VoxelPart
extends Node3D
## A VoxelGrid with its mesh and hitbox. Used for live body parts and for debris alike.
## The grid is centred on this node: cell c's min corner sits at (c - size/2) * VOXEL.

var grid: VoxelGrid
var limb := ""
var segment := "upper"  # arms/legs: "upper" (upper arm, thigh) or "lower" (forearm, shin); "joint" for joint blocks
var last_hit := Vector3.ZERO  # world centre of the cell the last carve_world started from
var color := Color.WHITE
var owner_body: LimbBody
var rig: Node          # the live BodyRig, or null on debris
var debris: RigidBody3D  # set when this part is a loose piece or a ragdoll part
var mesh_instance: MeshInstance3D
var hitbox: Area3D
## Collision boxes in this node's space, for a part that is not a plain box (the T torso):
## its hitbox and, as debris, its colliders. Empty = the grid's whole box.
var boxes: Array[AABB] = []

static var _material: StandardMaterial3D

func setup(g: VoxelGrid, limb_name: String, c: Color, body: LimbBody, owner_rig: Node) -> VoxelPart:
	grid = g
	limb = limb_name
	color = c
	owner_body = body
	rig = owner_rig
	name = "Voxels"
	mesh_instance = MeshInstance3D.new()
	mesh_instance.name = "Mesh"
	if _material == null:
		_material = VoxelMesher.material()
	mesh_instance.material_override = _material
	add_child(mesh_instance)
	hitbox = Area3D.new()
	hitbox.name = "Hitbox"
	hitbox.collision_layer = BodyRig.LAYER_HITBOX
	hitbox.collision_mask = 0
	hitbox.monitoring = false
	hitbox.set_meta("limb", limb)
	hitbox.set_meta("owner_body", body)
	hitbox.set_meta("rig", owner_rig)
	hitbox.set_meta("voxel_part", self)
	_make_hitbox_shapes()
	add_child(hitbox)
	rebuild()
	return self

## The boxes that make up this part's outline (see `boxes`).
func collision_boxes() -> Array[AABB]:
	if not boxes.is_empty():
		return boxes
	var s := Vector3(grid.size) * BodyRig.VOXEL
	return [AABB(-s / 2.0, s)]

func set_boxes(list: Array[AABB]) -> void:
	boxes = list
	_make_hitbox_shapes()

func _make_hitbox_shapes() -> void:
	for c in hitbox.get_children():
		hitbox.remove_child(c)
		c.free()
	for b in collision_boxes():
		var cs := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = b.size
		cs.shape = shape
		cs.position = b.get_center()
		hitbox.add_child(cs)

func rebuild() -> void:
	mesh_instance.mesh = VoxelMesher.build(grid, color, BodyRig.VOXEL)

## World point -> grid units.
func to_grid(p: Vector3) -> Vector3:
	return (global_transform.affine_inverse() * p) / BodyRig.VOXEL + Vector3(grid.size) / 2.0

func dir_to_grid(d: Vector3) -> Vector3:
	return (global_basis.inverse() * d).normalized()

func from_grid(g: Vector3) -> Vector3:
	return global_transform * ((g - Vector3(grid.size) / 2.0) * BodyRig.VOXEL)

## First solid voxel along a world segment: {position, normal, cell}, or {} if it passes through.
func ray_world(from: Vector3, to: Vector3) -> Dictionary:
	var o := to_grid(from)
	var e := to_grid(to)
	var h := grid.raycast(o, e - o, (e - o).length())
	if h.is_empty():
		return {}
	var gp: Vector3 = o + (e - o).normalized() * h.t
	return {"position": from_grid(gp), "normal": (global_basis * Vector3(h.normal)).normalized(), "cell": h.cell}

## Cuts a wound where a hit landed. Returns the grids that came loose (caller spawns them).
func carve_world(point: Vector3, dir: Vector3, kind: int) -> Array:
	var d := dir_to_grid(dir)
	var g := to_grid(point)
	# find the first solid cell from just outside the hit point, along the attack
	var h := grid.raycast(g - d * 1.5, d, 1.5 + Vector3(grid.size).length())
	var cell: Vector3i
	if h.is_empty():
		var inside := g + d * 0.5
		cell = Vector3i(clampi(int(floor(inside.x)), 0, grid.size.x - 1), clampi(int(floor(inside.y)), 0, grid.size.y - 1), clampi(int(floor(inside.z)), 0, grid.size.z - 1))
	else:
		cell = h.cell
	last_hit = from_grid(grid.cell_center(cell))
	if grid.carve(Wound.cells(kind, cell, d, grid.size)) == 0:
		return []
	var pieces := grid.split_disconnected()
	rebuild()
	return pieces

## World transform for a loose piece's centre, so it appears exactly where its cells were.
func piece_transform(piece: VoxelGrid) -> Transform3D:
	var centre := Vector3(piece.offset - grid.offset) + Vector3(piece.size) / 2.0
	return global_transform * Transform3D(Basis(), (centre - Vector3(grid.size) / 2.0) * BodyRig.VOXEL)

## The same wound as carve_world, started from the cell at world `point` with no search for
## solid cells: carves only where the wound overlaps this grid (a neighbouring part's hit).
func carve_near(point: Vector3, dir: Vector3, kind: int) -> Array:
	var g := to_grid(point)
	var cell := Vector3i(floori(g.x), floori(g.y), floori(g.z))
	if grid.carve(Wound.cells(kind, cell, dir_to_grid(dir), grid.size)) == 0:
		return []
	var pieces := grid.split_disconnected()
	rebuild()
	return pieces
