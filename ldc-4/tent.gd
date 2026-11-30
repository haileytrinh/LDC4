extends StaticBody2D
## Draws the tent over the wolf and hunters while they are behind it (further up the screen),
## and under them while they are in front. Attach to each Tent StaticBody2D.

## How far below this node's origin the tent's visible base is (pixels)
@export var base_offset := 128.0
## Half the tent's visible width, plus a little slack
@export var half_width := 250.0
const FRONT_Z := 0
const BEHIND_Z := 11   # above the wolf (1) and hunters (10)

var actors: Array[Node2D] = []


func _ready() -> void:
	z_index = FRONT_Z
	await get_tree().process_frame   # let the level finish adding everything
	var w := get_tree().get_first_node_in_group("wolf")
	if w:
		actors.append(w)
	for h in get_tree().get_nodes_in_group("hunters"):
		actors.append(h)


func _process(_delta: float) -> void:
	var base_y := global_position.y + base_offset
	var behind := false
	for a in actors:
		if not is_instance_valid(a):
			continue
		var d := a.global_position - global_position
		if absf(d.x) < half_width and a.global_position.y < base_y:
			behind = true
			break
	z_index = BEHIND_Z if behind else FRONT_Z
