@tool
extends EditorScript
## File > Run with the area scene open. Repaints the Walls layer from the floor plan below,
## using the seamless wall_atlas texture. BACK UP YOUR SCENE FIRST: it clears the layer.
## Units are cells of 100 px measured from ORIGIN (the map's top-left corner in world pixels).

const ORIGIN := Vector2(0, 0)
const CELL := 100.0
const MAP_CELLS := Vector2(36, 16)
const SOURCE_ID := 1               # your TileSet's atlas source
## Optional rock art placed over the SOLIDS (leave empty for none)
const SOLID_ART := ["res://art/rock_a.png", "res://art/rock_b.png"]

# x, y, width, height in cells
const FLOORS := [
	Rect2(1, 5, 4, 4),
	Rect2(5, 6, 3, 2),
	Rect2(8, 3, 20, 9),
	Rect2(16.5, 0.8, 3, 2.2),
	Rect2(28, 6, 8, 2),
	Rect2(32, 3.5, 2, 2.5),
]
const SOLIDS := [
	Rect2(10, 5, 2, 1.5),
	Rect2(13.5, 5, 2, 1.5),
	Rect2(20.5, 5, 2, 1.5),
	Rect2(24, 5, 2, 1.5),
	Rect2(11, 9.5, 2, 1.5),
	Rect2(23, 9.5, 2, 1.5),
	Rect2(17, 8.7, 2, 1.5),
]


func _run() -> void:
	var root := get_scene()
	var walls := root.get_node("NavigationRegion2D/Walls") as TileMapLayer
	walls.clear()
	var step := 16.0
	for ty in int(MAP_CELLS.y * CELL / step):
		for tx in int(MAP_CELLS.x * CELL / step):
			var p := ORIGIN + Vector2(tx + 0.5, ty + 0.5) * step
			if not _is_open(p):
				var cell := walls.local_to_map(walls.to_local(p))
				# the atlas is an 8x8 grid, so repeating it every 8 tiles tiles the texture seamlessly
				walls.set_cell(cell, SOURCE_ID, Vector2i(posmod(cell.x, 8), posmod(cell.y, 8)))
	_place_solid_art(root)
	print("Walls repainted")


func _is_open(p: Vector2) -> bool:
	var q := (p - ORIGIN) / CELL
	for s in SOLIDS:
		if s.has_point(q):
			return false
	for f in FLOORS:
		if f.has_point(q):
			return true
	return false


func _place_solid_art(root: Node) -> void:
	var old := root.get_node_or_null("SolidArt")
	if old:
		old.free()
	if SOLID_ART.is_empty():
		return
	var holder := Node2D.new()
	holder.name = "SolidArt"
	holder.z_index = -4
	root.add_child(holder)
	holder.owner = root
	var i := 0
	for s in SOLIDS:
		var sp := Sprite2D.new()
		sp.texture = load(SOLID_ART[i % SOLID_ART.size()])
		sp.position = ORIGIN + (s.position + s.size * 0.5) * CELL
		sp.scale = Vector2(4, 4)
		holder.add_child(sp)
		sp.owner = root
		i += 1
