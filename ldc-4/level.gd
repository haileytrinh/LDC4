extends Node2D


## Drag your Wolf node here in the Inspector
@export var wolf: CharacterBody2D
## Drag a full-screen black ColorRect (inside a CanvasLayer) here
@export var fade: ColorRect
@export var fade_time := 0.4
## Camera won't scroll past this rectangle (x, y, width, height in world pixels)
@export var camera_bounds := Rect2(-872, -690, 1860, 1373)

var checkpoint_pos := Vector2.ZERO
var respawning := false
var cam: Camera2D
var base_zoom := Vector2.ONE
var revealed := false
var revealing := false
var reveal_hold := false   # true while the wolf must stand still
var reveal_weight := 0.0
var reveal_center := Vector2.ZERO
var reveal_target_zoom := Vector2.ONE

## Optional: an Area2D at the entrance of the clearing. The first time the wolf walks in,
## the camera pulls back to show the whole area for reveal_time seconds.
@export var reveal_trigger: Area2D
@export var reveal_time := 6.0
## World area to frame during the reveal. Defaults to camera_bounds.
@export var reveal_rect := Rect2()
@export var reveal_zoom_time := 1.2

## Which scene to load when the wolf reaches the exit
@export_file("*.tscn") var next_level: String
var finished := false

func _ready() -> void:
	cam = wolf.get_node("Camera2D")
	cam.limit_left = int(camera_bounds.position.x)
	cam.limit_top = int(camera_bounds.position.y)
	cam.limit_right = int(camera_bounds.end.x)
	cam.limit_bottom = int(camera_bounds.end.y)
	# scene_file_path is "res://area3.tscn", so compare with get_file()
	if scene_file_path.get_file() == "area3.tscn":
		cam.zoom = Vector2(0.75, 0.75)
	base_zoom = cam.zoom
	if reveal_trigger:
		reveal_trigger.body_entered.connect(_on_reveal_entered)

	add_to_group("level")
	add_child(PauseMenu.new())
	checkpoint_pos = wolf.global_position  # the start of the level is the first checkpoint
	fade.color.a = 1.0
	fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cam.force_update_scroll()   # snap the camera onto the wolf before the first frame
	_fade_in()
	# Load the next level in the background while the player plays this one
	if not next_level.is_empty():
		ResourceLoader.load_threaded_request(next_level)
	for h in get_tree().get_nodes_in_group("hunters"):
		h.caught_player.connect(_on_caught)


func _on_reveal_entered(body: Node) -> void:
	if revealed or not body.is_in_group("wolf"):
		return
	revealed = true
	_play_reveal()


## Pulls the camera back to show the whole area, holds, then returns to the wolf.
## Nothing is frozen: the wolf and hunters keep moving the whole time.
func _play_reveal() -> void:
	var rect := reveal_rect if reveal_rect.has_area() else camera_bounds
	var view := get_viewport().get_visible_rect().size
	var z := minf(view.x / rect.size.x, view.y / rect.size.y)
	reveal_center = rect.get_center()
	reveal_target_zoom = Vector2(z, z)
	var old_limits := [cam.limit_left, cam.limit_top, cam.limit_right, cam.limit_bottom]
	# Limits would stop the camera from centring on the map while zoomed out
	cam.limit_left = -10000000
	cam.limit_top = -10000000
	cam.limit_right = 10000000
	cam.limit_bottom = 10000000
	revealing = true
	reveal_hold = true
	wolf.frozen = true   # the wolf stands still; hunters keep moving

	var t := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	t.tween_property(self, "reveal_weight", 1.0, reveal_zoom_time)
	t.tween_interval(reveal_time)
	t.tween_callback(_release_wolf)
	t.tween_property(self, "reveal_weight", 0.0, reveal_zoom_time)
	await t.finished

	revealing = false
	cam.zoom = base_zoom
	cam.offset = Vector2.ZERO
	cam.limit_left = old_limits[0]
	cam.limit_top = old_limits[1]
	cam.limit_right = old_limits[2]
	cam.limit_bottom = old_limits[3]


func _release_wolf() -> void:
	reveal_hold = false
	if not respawning:
		wolf.frozen = false


func _process(_delta: float) -> void:
	if revealing and wolf:
		# The camera follows the wolf, so re-aim the offset every frame as he moves
		cam.zoom = base_zoom.lerp(reveal_target_zoom, reveal_weight)
		cam.offset = (reveal_center - wolf.global_position) * reveal_weight


## Called by checkpoint.gd
func set_checkpoint(pos: Vector2) -> void:
	checkpoint_pos = pos


func _on_caught() -> void:
	if respawning:
		return  # two hunters catching the wolf on the same frame
	respawning = true
	wolf.frozen = true

	var t = create_tween()
	t.tween_property(fade, "color:a", 1.0, fade_time)
	await t.finished

	wolf.global_position = checkpoint_pos
	wolf.velocity = Vector2.ZERO
	get_tree().call_group("resettable", "reset")
	await get_tree().create_timer(0.2).timeout

	t = create_tween()
	t.tween_property(fade, "color:a", 0.0, fade_time)
	await t.finished

	wolf.frozen = reveal_hold   # stay frozen if a reveal is still holding
	respawning = false

## Stays black for two frames so the first (heavy) frames of a new level never show,
## then fades in.
func _fade_in() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	create_tween().tween_property(fade, "color:a", 0.0, fade_time)


func finish_level() -> void:
	if finished or respawning:
		return
	finished = true
	wolf.frozen = true
	var t = create_tween()
	t.tween_property(fade, "color:a", 1.0, fade_time)
	await t.finished
	if next_level.is_empty():
		push_warning("No next_level set on this level")
		return
	# Already loading in the background since _ready; this waits for it if it isn't done
	var packed := ResourceLoader.load_threaded_get(next_level) as PackedScene
	if packed:
		get_tree().change_scene_to_packed(packed)
	else:
		get_tree().change_scene_to_file(next_level)
