extends Node2D
## Final scene. The wolf walks out of the woods toward the pen. Crossing the PenTrigger
## starts the ending: camera pans to the sleeping pigs, the front pig wakes up with a "!",
## the wolf pounces, the screen fades to black and the thank-you scene loads.

## Camera won't scroll past this rectangle (x, y, width, height in world pixels)
@export var camera_bounds := Rect2(-2100, -704, 4400, 1408)
@export var fade_time := 0.8
@export_file("*.tscn") var next_scene := "res://end_screen.tscn"

@export_group("Ending cutscene")
## Seconds the camera takes to pan over to the pigs
@export var pan_time := 1.8
## Seconds the camera rests on the sleeping pigs before the front one wakes
@export var linger_time := 3.0
## Seconds the "!" shows before the wolf moves
@export var alert_time := 1.1
@export var pounce_time := 0.8
@export var pounce_height := 140.0
## 0 = camera centres on the pigs, 1 = stays on the wolf. A little wolf keeps him in frame.
@export_range(0.0, 1.0) var pan_wolf_bias := 0.25
## How far through the pounce (0 = takeoff, 1 = landing) the fade to black begins
@export_range(0.0, 1.0) var fade_start := 0.55
## Seconds the fade to black takes. Higher = slower.
@export var final_fade_time := 1.4
## Seconds of black before the thank-you scene loads
@export var black_hold := 0.2

@onready var wolf: CharacterBody2D = $World/Wolf
@onready var front_pig: AnimatedSprite2D = $"World/Pig Front"
@onready var fade: ColorRect = $"Transition Screen/ColorRect"
@onready var trigger: Area2D = $PenTrigger
@onready var cut_cam: Camera2D = $CutsceneCamera

var started := false


func _ready() -> void:
	add_child(PauseMenu.new())
	for cam: Camera2D in [wolf.get_node("Camera2D"), cut_cam]:
		cam.limit_left = int(camera_bounds.position.x)
		cam.limit_top = int(camera_bounds.position.y)
		cam.limit_right = int(camera_bounds.end.x)
		cam.limit_bottom = int(camera_bounds.end.y)

	fade.color.a = 1.0
	create_tween().tween_property(fade, "color:a", 0.0, fade_time)
	trigger.body_entered.connect(_on_trigger_entered)


func _on_trigger_entered(body: Node) -> void:
	if started or not body.is_in_group("wolf"):
		return
	started = true
	_play_ending()


func _pig_center() -> Vector2:
	var sum := Vector2.ZERO
	var pigs := get_tree().get_nodes_in_group("pigs")
	for p: Node2D in pigs:
		sum += p.global_position
	return sum / maxf(pigs.size(), 1)


func _play_ending() -> void:
	# 1. wolf stops, camera pans from him over to the pigs
	wolf.frozen = true
	wolf.velocity = Vector2.ZERO
	wolf.anim.flip_h = false
	wolf.anim.play("Idle")

	var wolf_cam: Camera2D = wolf.get_node("Camera2D")
	cut_cam.enabled = true
	cut_cam.global_position = wolf_cam.get_screen_center_position()
	cut_cam.make_current()

	var focus := _pig_center().lerp(wolf.global_position, pan_wolf_bias)
	var pan := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	pan.tween_property(cut_cam, "global_position", focus, pan_time)
	await pan.finished

	# 2. everybody sleeps for a few seconds
	await get_tree().create_timer(linger_time).timeout

	# 3. the front pig wakes up
	front_pig.wake_up(wolf.global_position)
	var alert := await _show_alert(front_pig)
	await get_tree().create_timer(alert_time).timeout
	create_tween().tween_property(alert, "modulate:a", 0.0, 0.2)

	# 4. wolf pounces onto the pigs by himself
	var from := wolf.global_position
	var to := front_pig.global_position + Vector2(-90, 10)
	wolf.anim.play("Run")
	var leap := create_tween()
	leap.tween_method(_leap_step.bind(from, to), 0.0, 1.0, pounce_time) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

	# 5. the fade to black starts while the wolf is still in the air, so the screen is
	#    already darkening as he lands. The shake plays during the fade.
	var out := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	out.tween_interval(pounce_time * fade_start)
	out.tween_property(fade, "color:a", 1.0, final_fade_time)

	await leap.finished
	wolf.anim.play("Idle")
	_shake(0.3, 14.0)

	await out.finished
	await get_tree().create_timer(black_hold).timeout
	get_tree().change_scene_to_file(next_scene)


func _leap_step(p: float, from: Vector2, to: Vector2) -> void:
	wolf.global_position = from.lerp(to, p) + Vector2(0.0, -sin(p * PI) * pounce_height)


## Pops a red "!" over the pig, same colour as the hunters' alert.
func _show_alert(pig: Node2D) -> Label:
	var label := Label.new()
	label.text = "!"
	label.add_theme_font_size_override("font_size", 96)
	label.add_theme_color_override("font_color", Color("#E04030"))
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 12)
	label.z_index = 20
	$World.add_child(label)
	label.reset_size()
	label.pivot_offset = label.size * 0.5
	label.global_position = pig.global_position + Vector2(-label.size.x * 0.5, -190.0)
	label.scale = Vector2.ZERO

	var pop := create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	pop.tween_property(label, "scale", Vector2.ONE, 0.25)
	# the pig hops up as it wakes
	var hop := create_tween()
	hop.tween_property(pig, "position:y", pig.position.y - 28.0, 0.12).set_ease(Tween.EASE_OUT)
	hop.tween_property(pig, "position:y", pig.position.y, 0.12).set_ease(Tween.EASE_IN)
	await pop.finished
	return label


func _shake(duration: float, strength: float) -> void:
	var t := 0.0
	while t < duration:
		var k := 1.0 - t / duration
		cut_cam.offset = Vector2(randf_range(-1, 1), randf_range(-1, 1)) * strength * k
		await get_tree().process_frame
		t += get_process_delta_time()
	cut_cam.offset = Vector2.ZERO
