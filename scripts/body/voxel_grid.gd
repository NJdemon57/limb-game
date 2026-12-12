class_name VoxelGrid
extends RefCounted
## One body part's voxels: which cells are solid, where the part is held (its anchor),
## and the queries carving needs: split off loose cells, is the hand/foot still on, ray walk.
## Units are cells: cell i spans [i, i+1] on each axis.

enum Anchor { TOP, BOTTOM, NONE }

const END_LAYERS := 3
const _DIRS: Array[Vector3i] = [Vector3i(1, 0, 0), Vector3i(-1, 0, 0), Vector3i(0, 1, 0),
	Vector3i(0, -1, 0), Vector3i(0, 0, 1), Vector3i(0, 0, -1)]

var size: Vector3i
var anchor: int
var root_size: Vector3i   # size of the original, uncut part
var offset: Vector3i      # where this grid's cell 0 sits inside the original part
var _cells: PackedByteArray
var _count := 0

func _init(s: Vector3i, a := Anchor.NONE, fill := true) -> void:
	size = s
	anchor = a
	root_size = s
	_cells.resize(s.x * s.y * s.z)
	if fill:
		_cells.fill(1)
		_count = _cells.size()

func _idx(c: Vector3i) -> int:
	return c.x + size.x * (c.y + size.y * c.z)

func in_bounds(c: Vector3i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.z >= 0 and c.x < size.x and c.y < size.y and c.z < size.z

func is_solid(c: Vector3i) -> bool:
	return in_bounds(c) and _cells[_idx(c)] == 1

func count() -> int:
	return _count

func carve(cells: Array) -> int:
	var removed := 0
	for c in cells:
		if is_solid(c):
			_cells[_idx(c)] = 0
			removed += 1
	_count -= removed
	return removed

func cell_center(c: Vector3i) -> Vector3:
	return Vector3(c) + Vector3(0.5, 0.5, 0.5)

func is_skin_face(c: Vector3i, n: Vector3i) -> bool:
	var r := offset + c + n
	return r.x < 0 or r.y < 0 or r.z < 0 or r.x >= root_size.x or r.y >= root_size.y or r.z >= root_size.z

## Cells 6-connected to the start cells, as a byte mask.
func _flood(starts: Array) -> PackedByteArray:
	var seen := PackedByteArray()
	seen.resize(_cells.size())
	var stack: Array[Vector3i] = []
	for s in starts:
		if is_solid(s) and seen[_idx(s)] == 0:
			seen[_idx(s)] = 1
			stack.append(s)
	while not stack.is_empty():
		var c: Vector3i = stack.pop_back()
		for d in _DIRS:
			var n := c + d
			if is_solid(n) and seen[_idx(n)] == 0:
				seen[_idx(n)] = 1
				stack.append(n)
	return seen

func _layer_cells(y: int) -> Array:
	var out := []
	for x in size.x:
		for z in size.z:
			out.append(Vector3i(x, y, z))
	return out

func _components() -> Array:
	## Every connected component as an Array of cells.
	var seen := PackedByteArray()
	seen.resize(_cells.size())
	var comps := []
	for z in size.z:
		for y in size.y:
			for x in size.x:
				var c := Vector3i(x, y, z)
				if not is_solid(c) or seen[_idx(c)] == 1:
					continue
				var comp := []
				var stack: Array[Vector3i] = [c]
				seen[_idx(c)] = 1
				while not stack.is_empty():
					var cur: Vector3i = stack.pop_back()
					comp.append(cur)
					for d in _DIRS:
						var n := cur + d
						if is_solid(n) and seen[_idx(n)] == 0:
							seen[_idx(n)] = 1
							stack.append(n)
				comps.append(comp)
	return comps

## Removes every cell not held by the anchor (or, with no anchor, not in the largest piece)
## and returns them as new grids, cropped to their bounds.
func split_disconnected() -> Array:
	var comps := _components()
	if comps.size() <= 1 and anchor == Anchor.NONE:
		return []
	var keep := {}
	if anchor == Anchor.NONE:
		var best := 0
		for i in comps.size():
			if comps[i].size() > comps[best].size():
				best = i
		keep[best] = true
	else:
		var held := _flood(_layer_cells(size.y - 1 if anchor == Anchor.TOP else 0))
		for i in comps.size():
			if held[_idx(comps[i][0])] == 1:
				keep[i] = true
	var out := []
	for i in comps.size():
		if keep.has(i):
			continue
		out.append(_extract(comps[i]))
	return out

func _extract(comp: Array) -> VoxelGrid:
	var lo: Vector3i = comp[0]
	var hi: Vector3i = comp[0]
	for c in comp:
		lo = Vector3i(mini(lo.x, c.x), mini(lo.y, c.y), mini(lo.z, c.z))
		hi = Vector3i(maxi(hi.x, c.x), maxi(hi.y, c.y), maxi(hi.z, c.z))
	var g := VoxelGrid.new(hi - lo + Vector3i.ONE, Anchor.NONE, false)
	g.root_size = root_size
	g.offset = offset + lo
	for c in comp:
		g._cells[g._idx(c - lo)] = 1
		_cells[_idx(c)] = 0
	g._count = comp.size()
	_count -= comp.size()
	return g

## True while the hand/foot (the END_LAYERS furthest from the anchor) still has cells.
## Call after split_disconnected(), so only held cells remain.
func end_attached() -> bool:
	if anchor == Anchor.NONE:
		return true
	for i in mini(END_LAYERS, size.y):
		var y := i if anchor == Anchor.TOP else size.y - 1 - i
		for c in _layer_cells(y):
			if is_solid(c):
				return true
	return false

## Walks a ray through the cells (Amanatides–Woo). Returns {cell, normal, t} of the first
## solid cell, or {} if it passes through. t is in ray-direction units (dir is normalised).
func raycast(origin: Vector3, dir: Vector3, max_t: float) -> Dictionary:
	if dir.length() < 1e-6:
		return {}
	dir = dir.normalized()
	# clip to the grid's box
	var t0 := 0.0
	var t1 := max_t
	var entry_axis := -1
	for a in 3:
		if absf(dir[a]) < 1e-9:
			if origin[a] < 0.0 or origin[a] > size[a]:
				return {}
			continue
		var ta := (0.0 - origin[a]) / dir[a]
		var tb := (size[a] - origin[a]) / dir[a]
		if ta > tb:
			var tmp := ta; ta = tb; tb = tmp
		if ta > t0:
			t0 = ta
			entry_axis = a
		t1 = minf(t1, tb)
		if t0 > t1:
			return {}
	var p := origin + dir * (t0 + 1e-5)
	var c := Vector3i(clampi(int(floor(p.x)), 0, size.x - 1), clampi(int(floor(p.y)), 0, size.y - 1), clampi(int(floor(p.z)), 0, size.z - 1))
	var normal := Vector3i.ZERO
	if entry_axis >= 0:
		normal[entry_axis] = -1 if dir[entry_axis] > 0 else 1
	var step := Vector3i(signi(int(signf(dir.x))), signi(int(signf(dir.y))), signi(int(signf(dir.z))))
	var t_max := Vector3(INF, INF, INF)
	var t_delta := Vector3(INF, INF, INF)
	for a in 3:
		if step[a] != 0:
			var boundary := float(c[a] + (1 if step[a] > 0 else 0))
			t_max[a] = (boundary - origin[a]) / dir[a]
			t_delta[a] = absf(1.0 / dir[a])
	var t := t0
	while in_bounds(c) and t <= t1:
		if is_solid(c):
			return {"cell": c, "normal": normal, "t": t}
		var a := 0
		if t_max.y < t_max[a]: a = 1
		if t_max.z < t_max[a]: a = 2
		t = t_max[a]
		t_max[a] += t_delta[a]
		c[a] += step[a]
		normal = Vector3i.ZERO
		normal[a] = -step[a]
	return {}
