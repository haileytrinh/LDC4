@tool
extends EditorScript
## File > Run AFTER painting the walls. Scatters trees along the wall edge that touches open floor.
## Re-running replaces the old "Trees" node. Set EXCLUDE to the same SOLIDS rects you used in
## the paint script so no trees grow on bonfires or rocks (units: cells of 100 px from ORIGIN).

const ORIGIN := Vector2(0, 0)
const CELL := 100.0
const EXCLUDE := [
	# Area 2: Rect2(26, 4, 4, 3),
	# Area 3: Rect2(10, 5, 2, 1.5), Rect2(13.5, 5, 2, 1.5), Rect2(20.5, 5, 2, 1.5), Rect2(24, 5, 2, 1.5),
	#         Rect2(11, 9.5, 2, 1.5), Rect2(23, 9.5, 2, 1.5), Rect2(17, 8.7, 2, 1.5),
]
const TREES := ["res://art/tree_c.png"]
const MIN_DIST := 56.0     # canopy should be about twice this wide
const JITTER := 8.0


func _run() -> void:
	var root := get_scene()
	var walls := root.get_node("NavigationRegion2D/Walls") as TileMapLayer
	var old := root.get_node_or_null("Trees")
	if old:
		old.free()
	var trees := Node2D.new()
	trees.name = "Trees"
	trees.y_sort_enabled = true
	trees.z_index = -5
	root.add_child(trees)
	trees.owner = root
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var placed: Array[Vector2] = []
	var cells := walls.get_used_cells()
	cells.sort()
	for c in cells:
		if not _touches_open(walls, c):
			continue
		var p := walls.to_global(walls.map_to_local(c)) \
				+ Vector2(rng.randf_range(-JITTER, JITTER), rng.randf_range(-JITTER, JITTER))
		if _excluded(p):
			continue
		var close := false
		for q in placed:
			if q.distance_to(p) < MIN_DIST:
				close = true
				break
		if close:
			continue
		placed.append(p)
		var s := Sprite2D.new()
		s.texture = load(TREES[rng.randi() % TREES.size()])
		s.position = trees.to_local(p)
		s.flip_h = rng.randf() < 0.5
		s.scale = Vector2(4, 4) * rng.randf_range(0.9, 1.1)
		s.offset = Vector2(0, -s.texture.get_height() * 0.5)  # trunk base sits at the node origin
		trees.add_child(s)
		s.owner = root
	print("Placed %d trees" % placed.size())


func _excluded(p: Vector2) -> bool:
	var q := (p - ORIGIN) / CELL
	for r in EXCLUDE:
		if r.grow(0.3).has_point(q):
			return true
	return false


func _touches_open(walls: TileMapLayer, c: Vector2i) -> bool:
	for dx in [-1, 0, 1]:
		for dy in [-1, 0, 1]:
			if (dx != 0 or dy != 0) and walls.get_cell_source_id(c + Vector2i(dx, dy)) == -1:
				return true
	return false
