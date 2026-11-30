extends CanvasLayer
class_name PauseMenu
## Esc or P pauses. Resume / Restart level / Quit to title. W/S or arrows move, Enter / Space confirms.
## Level.gd adds this automatically, so no scene setup is needed.

@export_file("*.tscn") var title_scene := "res://title_screen.tscn"

var root: Control
var buttons: Array[Button] = []
var labels := {}


func _ready() -> void:
	layer = 50
	process_mode = Node.PROCESS_MODE_ALWAYS   # keeps working while the tree is paused
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.visible = false
	add_child(root)

	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	box.custom_minimum_size = Vector2(320, 0)
	center.add_child(box)

	var title := Label.new()
	title.text = "PAUSED"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 56)
	title.add_theme_color_override("font_color", Color("#E8913A"))
	box.add_child(title)

	buttons = [
		_make_button(box, "Resume", resume),
		_make_button(box, "Restart level", _restart),
		_make_button(box, "Quit to title", _quit_to_title),
	]


func _make_button(parent: Control, text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 54)
	b.add_theme_font_size_override("font_size", 28)
	b.pressed.connect(action)
	b.mouse_entered.connect(b.grab_focus)
	labels[b] = text
	b.focus_entered.connect(_refresh_labels)
	b.focus_exited.connect(_refresh_labels)
	parent.add_child(b)
	return b


func _refresh_labels() -> void:
	for b in buttons:
		b.text = "> %s <" % labels[b] if b.has_focus() else labels[b]


func _unhandled_input(event: InputEvent) -> void:
	# W/S (or arrows) move, E selects, same as the title screen
	if get_tree().paused:
		if event.is_action_pressed("move_up"):
			_move_focus(-1)
			get_viewport().set_input_as_handled()
			return
		elif event.is_action_pressed("move_down"):
			_move_focus(1)
			get_viewport().set_input_as_handled()
			return
		elif event.is_action_pressed("interact"):
			# Mark the input handled BEFORE pressing: Restart / Quit free this node,
			# and get_viewport() is null afterwards.
			var focused := get_viewport().gui_get_focus_owner()
			get_viewport().set_input_as_handled()
			if focused is Button:
				(focused as Button).pressed.emit()
			return
	var is_pause: bool = event.is_action_pressed("ui_cancel")
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo and key.keycode == KEY_P:
		is_pause = true
	if not is_pause:
		return
	get_viewport().set_input_as_handled()
	if get_tree().paused:
		resume()
	else:
		_pause()


func _move_focus(step: int) -> void:
	var i := buttons.find(get_viewport().gui_get_focus_owner())
	buttons[wrapi(i + step, 0, buttons.size())].grab_focus()


func _pause() -> void:
	var level := get_tree().get_first_node_in_group("level")
	if level and (level.finished or level.respawning):
		return   # don't pause in the middle of a fade
	var scene := get_tree().current_scene
	if scene and scene.get("started") == true:
		return   # the ending cutscene is playing
	get_tree().paused = true
	root.visible = true
	buttons[0].grab_focus()


func resume() -> void:
	get_tree().paused = false
	root.visible = false


func _restart() -> void:
	get_tree().paused = false
	get_tree().reload_current_scene()


func _quit_to_title() -> void:
	get_tree().paused = false
	get_tree().change_scene_to_file(title_scene)
