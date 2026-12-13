class_name VoxelWorld
extends RefCounted
## The level's voxel grid: 10 cm cells, each holding a material id (0 = empty).
## Stored run-length along x: rows[(y, z)] is a sorted list of Vector3i(x0, x1, id) covering
## cells x0 .. x1 - 1. Cell i spans [i * SIZE, (i + 1) * SIZE) on every axis.

const SIZE := 0.1
const INV := 10.0

var rows := {}  # Vector2i(y, z) -> Array[Vector3i]

## The cell index of a world coordinate (for positions; use roundi(v * INV) for boundaries).
static func cell_of(p: Vector3) -> Vector3i:
	return Vector3i(floori(p.x * INV), floori(p.y * INV), floori(p.z * INV))

## Fills cells x0 .. x1 - 1 of row (y, z) with id, overwriting what was there.
func add_run(y: int, z: int, x0: int, x1: int, id: int) -> void:
	if x1 <= x0:
		return
	var key := Vector2i(y, z)
	var row: Array = rows.get(key, [])
	var out: Array = []
	var placed := false
	for r: Vector3i in row:
		if r.y <= x0 or r.x >= x1:
			if not placed and r.x >= x1:
				out.append(Vector3i(x0, x1, id))
				placed = true
			out.append(r)
			continue
		if r.x < x0:
			out.append(Vector3i(r.x, x0, r.z))
		if not placed:
			out.append(Vector3i(x0, x1, id))
			placed = true
		if r.y > x1:
			out.append(Vector3i(x1, r.y, r.z))
	if not placed:
		out.append(Vector3i(x0, x1, id))
	rows[key] = out

## Fills the box of cells lo .. hi - 1.
func fill(lo: Vector3i, hi: Vector3i, id: int) -> void:
	for z in range(lo.z, hi.z):
		for y in range(lo.y, hi.y):
			add_run(y, z, lo.x, hi.x, id)

func get_cell(c: Vector3i) -> int:
	var row = rows.get(Vector2i(c.y, c.z))
	if row == null:
		return 0
	for r: Vector3i in row:
		if c.x < r.x:
			return 0
		if c.x < r.y:
			return r.z
	return 0

func is_solid(p: Vector3) -> bool:
	return get_cell(cell_of(p)) != 0

func solid_cells() -> int:
	var n := 0
	for key in rows:
		for r: Vector3i in rows[key]:
			n += r.y - r.x
	return n
