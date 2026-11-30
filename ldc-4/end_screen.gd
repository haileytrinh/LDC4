extends Control
## "Thank you" scene shown after the pigpen ending. Any key (or the button) goes back to the title screen.
@export_file("*.tscn") var title_scene := "res://title_screen.tscn"
## Ignore input for a moment so a key held during the fade can't skip the screen
@export var input_delay := 1.0
@export var fade_time := 0.6

@onready var button: Button = %ReturnButton
@onready var fade: ColorRect = $Fade

var ready_for_input := false
var leaving := false


func _ready() -> void:
	fade.color.a = 1.0
	create_tween().tween_property(fade, "color:a", 0.0, fade_time * 2.0)
	button.pressed.connect(_return_to_title)
	button.grab_focus()
	await get_tree().create_timer(input_delay).timeout
	ready_for_input = true


func _unhandled_input(event: InputEvent) -> void:
	if not ready_for_input:
		return
	if (event is InputEventKey or event is InputEventJoypadButton) and event.is_pressed() and not event.is_echo():
		_return_to_title()


func _return_to_title() -> void:
	if leaving or not ready_for_input:
		return
	leaving = true
	var t := create_tween()
	t.tween_property(fade, "color:a", 1.0, fade_time)
	await t.finished
	get_tree().change_scene_to_file(title_scene)
