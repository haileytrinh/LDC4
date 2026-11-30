extends Area2D
## The wolf presses E next to it and it tips over. Depending on the settings it can
## lure nearby hunters to a spot, ignite a Fire node, or both.
## Optional child PointLight2D (named "PointLight2D") gives it a glow.

## Hunters within this distance of the lantern hear it fall
@export var hear_radius := 1500.0
## Turn off for a lantern that only starts a fire
@export var lure_hunters := true
## Optional: where hunters walk to. Defaults to the lantern itself.
@export var lure_target: Node2D
## Optional: a Fire node (fire.gd) to ignite when the lantern falls
@export var fire: Node2D
## Optional: only these hunters respond. Leave empty to use Hear Radius instead.
@export var responders: Array[Node2D] = []
## Seconds the spark takes to run along the fuse before the fire catches
@export var fuse_time := 0.5
## Draw the glowing lines to the fire / lure target
@export var show_links := true
## Optional: swap to this texture when knocked over (otherwise the sprite just rotates)
@export var out_texture: Texture2D
## Floating "E" keycap that fades in while the wolf is close enough to press E
@export var show_prompt := true
## How far above the lantern the keycap hovers (pixels)
@export var prompt_height := 110.0

const FIRE_LINK := Color(1.0, 0.4, 0.15)
const LURE_LINK := Color(1.0, 0.85, 0.4)

var used := false
var light_energy := 1.0
var flame := 1.0          # flicker multiplier for the light and the links
var spark := -1.0         # 0..1 while the spark travels toward the fire
var clock := randf() * 10.0
var lit_texture: Texture2D
var tip_tween: Tween
var fuse_tween: Tween
var prompt: Node2D
var prompt_alpha := 0.0


func _ready() -> void:
	add_to_group("resettable")
	if has_node("PointLight2D"):
		light_energy = $PointLight2D.energy
	if has_node("Sprite2D"):
		lit_texture = $Sprite2D.texture
	# The links glow regardless of the level tint
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	mat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	material = mat
	if show_prompt:
		_make_prompt()


func _process(delta: float) -> void:
	clock += delta
	flame = 1.0 + 0.08 * sin(clock * 9.0) + 0.05 * sin(clock * 23.0)
	if has_node("PointLight2D"):
		$PointLight2D.energy = light_energy * flame
	queue_redraw()
	_update_prompt(delta)


func _draw() -> void:
	if not show_links:
		return
	var a := 0.12 if used else 0.2 + 0.25 * flame
	if fire:
		var end := to_local(fire.global_position)
		var c := FIRE_LINK
		c.a = a
		draw_dashed_line(Vector2.ZERO, end, c, 4.0, 14.0)
		if spark >= 0.0:
			draw_circle(end * spark, 9.0, Color(1.0, 0.9, 0.5, 1.0))
	if lure_hunters and lure_target:
		var c2 := LURE_LINK
		c2.a = a
		draw_dashed_line(Vector2.ZERO, to_local(lure_target.global_position), c2, 3.0, 8.0)


## Called by the wolf's interact key (see wolf.gd)
func interact() -> void:
	if used:
		return
	used = true
	set_process(false)
	_hide_prompt()
	_tip_over()
	# TODO: play lantern clatter sound here

	if fire:
		_run_fuse()

	if lure_hunters:
		var pos := lure_target.global_position if lure_target else global_position
		var listeners: Array = responders if not responders.is_empty() \
				else get_tree().get_nodes_in_group("hunters")
		for h in listeners:
			if responders.is_empty() and h.global_position.distance_to(global_position) > hear_radius:
				continue
			h.investigate(pos)


## Called by the level on respawn.
func reset() -> void:
	used = false
	spark = -1.0
	if tip_tween:
		tip_tween.kill()
	if fuse_tween:
		fuse_tween.kill()
	set_process(true)
	_hide_prompt()
	if has_node("Sprite2D"):
		$Sprite2D.rotation = 0.0
		if lit_texture:
			$Sprite2D.texture = lit_texture
	if has_node("PointLight2D"):
		$PointLight2D.energy = light_energy
	queue_redraw()


func _tip_over() -> void:
	if has_node("Sprite2D"):
		if out_texture:
			$Sprite2D.texture = out_texture
			$Sprite2D.self_modulate = Color(1,1,1,1)
		else:
			$Sprite2D.rotation = deg_to_rad(90)
	if has_node("PointLight2D"):
		if tip_tween:
			tip_tween.kill()
		tip_tween = create_tween()
		tip_tween.tween_property($PointLight2D, "energy", light_energy * 2.0, 0.05)  # flare as it falls
		tip_tween.tween_property($PointLight2D, "energy", 0.0, 0.25)                 # then it goes out


func _run_fuse() -> void:
	fuse_tween = create_tween()
	fuse_tween.tween_method(_set_spark, 0.0, 1.0, fuse_time)
	await fuse_tween.finished
	spark = -1.0
	queue_redraw()
	if used and fire:
		fire.ignite()


func _set_spark(v: float) -> void:
	spark = v
	queue_redraw()


# "Press E" prompt -------------------------------------------------------

const KEY_SIZE := 64.0
const KEY_FILL := Color(0.09, 0.08, 0.07, 0.92)
const KEY_EDGE := Color(1.0, 0.92, 0.7)

## The prompt is its own top-level node so it ignores the lantern's scale and tipping,
## and always stays upright.
func _make_prompt() -> void:
	prompt = Node2D.new()
	prompt.name = "InteractPrompt"
	prompt.top_level = true
	prompt.z_index = 100
	prompt.visible = false
	prompt.modulate.a = 0.0
	add_child(prompt)
	prompt.draw.connect(_draw_prompt)
	prompt.queue_redraw()


func _draw_prompt() -> void:
	var half := KEY_SIZE * 0.5
	var box := StyleBoxFlat.new()
	box.set_corner_radius_all(10)
	box.set_border_width_all(3)
	box.border_color = KEY_EDGE
	# soft drop shadow, then the keycap, then a little pointer toward the lantern
	box.bg_color = Color(0, 0, 0, 0.35)
	box.border_color = Color(0, 0, 0, 0.0)
	prompt.draw_style_box(box, Rect2(-half, -half + 5.0, KEY_SIZE, KEY_SIZE))
	box.bg_color = KEY_FILL
	box.border_color = KEY_EDGE
	prompt.draw_style_box(box, Rect2(-half, -half, KEY_SIZE, KEY_SIZE))
	prompt.draw_colored_polygon(PackedVector2Array([
		Vector2(-10, half + 1), Vector2(10, half + 1), Vector2(0, half + 15)]), KEY_EDGE)

	var font := ThemeDB.fallback_font
	var size := 40
	var text_h := font.get_ascent(size) - font.get_descent(size)
	prompt.draw_string(font, Vector2(-half, -half + (KEY_SIZE + text_h) * 0.5), "E",
			HORIZONTAL_ALIGNMENT_CENTER, KEY_SIZE, size, KEY_EDGE)


func _update_prompt(delta: float) -> void:
	if prompt == null:
		return
	var near := false
	if not used:
		var w := get_tree().get_first_node_in_group("wolf")
		if w and not w.frozen:
			# same test wolf.gd uses when E is pressed, so the prompt only shows when E will work
			var zone: Area2D = w.get_node_or_null("Interact Zone")
			near = zone != null and zone.overlaps_area(self)
	prompt_alpha = move_toward(prompt_alpha, 1.0 if near else 0.0, delta * 6.0)
	prompt.visible = prompt_alpha > 0.01
	prompt.modulate.a = prompt_alpha
	prompt.global_position = global_position + Vector2(0.0, -prompt_height + sin(clock * 4.0) * 5.0)


func _hide_prompt() -> void:
	prompt_alpha = 0.0
	if prompt:
		prompt.visible = false
