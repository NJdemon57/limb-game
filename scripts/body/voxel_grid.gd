class_name VoxelGrid
extends RefCounted
## One body part's voxels: which cells are solid, where the part is held (its anchor),
## and the queries carving needs: split off loose cells, is the hand/foot still on, ray walk.
## Units are cells: cell i spans [i, i+1] on each axis.
##
## Storage: one int per row of cells along X (row index y + size.y * z), one bit per cell.
## Whole rows are tested and flooded at once, which keeps carving fast in GDScript.

enum Anchor { TOP, BOTTOM, NONE }

const END_LAYERS := 3
const MAX_X := 62

var size: Vector3i
var anchor: int
var root_size: Vector3i   # size of the original, uncut part
var offset: Vector3i      # where this grid's cell 0 sits inside the original part
## The original part's shape, one row of bits per (y, z) of the original part (as _rows), for
## parts that are not plain boxes (the T torso). Empty = the full box. Shared by cut pieces.
var shape := PackedInt64Array()
var _rows: PackedInt64Array
var _full_row := 0
var _count := 0
var _seen: PackedInt64Array  # scratch: flooded bits per row

func _init(s: Vector3i, a := Anchor.NONE, fill := true) -> void:
	assert(s.x <= MAX_X)
	size = s
	anchor = a
	root_size = s
	_full_row = (1 << s.x) - 1
	_rows.resize(s.y * s.z)
	if fill:
		_rows.fill(_full_row)
		_count = s.x * s.y * s.z

func row(y: int, z: int) -> int:
	return _rows[y + size.y * z]

func in_bounds(c: Vector3i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.z >= 0 and c.x < size.x and c.y < size.y and c.z < size.z

func is_solid(c: Vector3i) -> bool:
	return in_bounds(c) and (_rows[c.y + size.y * c.z] >> c.x) & 1 == 1

func count() -> int:
	return _count

func carve(cells: Array) -> int:
	var removed := 0
	for c in cells:
		if is_solid(c):
			_rows[c.y + size.y * c.z] &= ~(1 << c.x)
			removed += 1
	_count -= removed
	return removed

## Removes cells from the part's shape itself (not a wound: their faces stay skin).
## Only on a fresh, uncut grid.
func trim(cells: Array) -> void:
	assert(offset == Vector3i.ZERO and size == root_size)
	if shape.is_empty():
		shape = _rows.duplicate()
	carve(cells)
	for c in cells:
		if in_bounds(c):
			shape[c.y + size.y * c.z] &= ~(1 << c.x)

## The original shape's row at (ry, rz) in original-part coordinates: bit x set where the
## part had a cell. 0 outside the part.
func shape_row(ry: int, rz: int) -> int:
	if ry < 0 or rz < 0 or ry >= root_size.y or rz >= root_size.z:
		return 0
	if shape.is_empty():
		return (1 << root_size.x) - 1
	return shape[ry + root_size.y * rz]

func cell_center(c: Vector3i) -> Vector3:
	return Vector3(c) + Vector3(0.5, 0.5, 0.5)

func is_skin_face(c: Vector3i, n: Vector3i) -> bool:
	var r := offset + c + n
	return r.x < 0 or r.y < 0 or r.z < 0 or r.x >= root_size.x or r.y >= root_size.y or r.z >= root_size.z

static func _popcount(v: int) -> int:
	var c := 0
	while v != 0:
		v &= v - 1
		c += 1
	return c

## Grows `bits` sideways along its row, staying inside `mask`.
static func _spread(bits: int, mask: int) -> int:
	bits &= mask
	while true:
		var n := (bits | (bits << 1) | (bits >> 1)) & mask
		if n == bits:
			return bits
		bits = n
	return bits

## Floods over solid cells from starting bits ({row index: bits}), adding to _seen.
## Returns {row index: bits} of every cell newly reached.
func _flood(starts: Dictionary) -> Dictionary:
	var sy := size.y
	var sz := size.z
	var added := {}
	var stack: Array[int] = []
	for r in starts:
		var b := _spread(starts[r] & ~_seen[r], _rows[r] & ~_seen[r])
		if b != 0:
			_seen[r] |= b
			added[r] = added.get(r, 0) | b
			stack.append(r)
	while not stack.is_empty():
		var r: int = stack.pop_back()
		var s: int = _seen[r]
		var y := r % sy
		var z := r / sy
		for k in 4:
			var nr := -1
			if k == 0 and y + 1 < sy: nr = r + 1
			elif k == 1 and y > 0: nr = r - 1
			elif k == 2 and z + 1 < sz: nr = r + sy
			elif k == 3 and z > 0: nr = r - sy
			if nr < 0:
				continue
			var free: int = _rows[nr] & ~_seen[nr]
			var touch := s & free
			if touch == 0:
				continue
			var b := _spread(touch, free)
			_seen[nr] |= b
			added[nr] = added.get(nr, 0) | b
			stack.append(nr)
	return added

static func _bits_total(d: Dictionary) -> int:
	var t := 0
	for r in d:
		t += _popcount(d[r])
	return t

func _anchor_starts() -> Dictionary:
	var out := {}
	var y := size.y - 1 if anchor == Anchor.TOP else 0
	for z in size.z:
		out[y + size.y * z] = _full_row
	return out

## Connected pieces among solid cells not yet flooded, each as {row index: bits}.
func _components() -> Array:
	var comps := []
	for r in _rows.size():
		while (_rows[r] & ~_seen[r]) != 0:
			var free: int = _rows[r] & ~_seen[r]
			comps.append(_flood({r: free & -free}))  # start from the lowest free bit
	return comps

## Removes every cell not held by the anchor (or, with no anchor, not in the largest piece)
## and returns them as new grids, cropped to their bounds.
func split_disconnected() -> Array:
	if _count == 0:
		return []
	_seen.resize(_rows.size())
	_seen.fill(0)
	if anchor == Anchor.NONE:
		var first := 0
		while _rows[first] == 0:
			first += 1
		if _bits_total(_flood({first: _rows[first] & -_rows[first]})) == _count:
			return []  # still one piece: the usual case
		_seen.fill(0)
		var comps := _components()
		var best := 0
		var sizes := []
		for c in comps:
			sizes.append(_bits_total(c))
		for i in comps.size():
			if sizes[i] > sizes[best]:
				best = i
		var out := []
		for i in comps.size():
			if i != best:
				out.append(_extract(comps[i]))
		return out
	if _bits_total(_flood(_anchor_starts())) == _count:
		return []  # everything still hangs from the anchor
	var out := []
	for comp in _components():
		out.append(_extract(comp))
	return out

## Moves the cells in comp ({row index: bits}) into a new grid cropped to their bounds.
func _extract(comp: Dictionary) -> VoxelGrid:
	var lo := Vector3i(size.x, size.y, size.z)
	var hi := Vector3i(-1, -1, -1)
	for r in comp:
		var b: int = comp[r]
		var y: int = r % size.y
		var z: int = r / size.y
		var xl := 0
		while (b >> xl) & 1 == 0:
			xl += 1
		var xh := size.x - 1
		while (b >> xh) & 1 == 0:
			xh -= 1
		lo = Vector3i(mini(lo.x, xl), mini(lo.y, y), mini(lo.z, z))
		hi = Vector3i(maxi(hi.x, xh), maxi(hi.y, y), maxi(hi.z, z))
	var g := VoxelGrid.new(hi - lo + Vector3i.ONE, Anchor.NONE, false)
	g.root_size = root_size
	g.offset = offset + lo
	g.shape = shape
	var n := 0
	for r in comp:
		var b: int = comp[r]
		var y: int = r % size.y - lo.y
		var z: int = r / size.y - lo.z
		g._rows[y + g.size.y * z] = b >> lo.x
		_rows[r] &= ~b
		n += _popcount(b)
	g._count = n
	_count -= n
	return g

## True while the hand/foot (the END_LAYERS furthest from the anchor) still has cells.
## Call after split_disconnected(), so only held cells remain.
## True if the far end (the last `layers` layers away from the anchor) still has voxels.
## Upper arm/leg segments use 1 layer: the elbow/knee row itself.
func end_attached(layers := END_LAYERS) -> bool:
	if anchor == Anchor.NONE:
		return true
	for i in mini(layers, size.y):
		var y := i if anchor == Anchor.TOP else size.y - 1 - i
		for z in size.z:
			if _rows[y + size.y * z] != 0:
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
	var step := Vector3i(int(signf(dir.x)), int(signf(dir.y)), int(signf(dir.z)))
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
