extends Control
## Title screen: Play / Exit. W/S or the arrow keys move, Enter / Space / E confirms.

## First gameplay scene
@export_file("*.tscn") var first_level := "res://area1.tscn"
@export var fade_time := 0.6

@onready var play_button: Button = %PlayButton
@onready var exit_button: Button = %ExitButton
@onready var fade: ColorRect = $Fade
@onready var wolf: Sprite2D = $Wolf

var buttons: Array[Button] = []
var labels := {}
var busy := false
var clock := 0.0


func _ready() -> void:
	buttons = [play_button, exit_button]
	for b in buttons:
		labels[b] = b.text
		b.focus_entered.connect(_refresh_labels)
		b.focus_exited.connect(_refresh_labels)
		b.mouse_entered.connect(b.grab_focus)
	play_button.pressed.connect(_on_play)
	exit_button.pressed.connect(_on_exit)
	play_button.grab_focus()
	_refresh_labels()

	fade.color.a = 1.0
	create_tween().tween_property(fade, "color:a", 0.0, fade_time)


func _process(delta: float) -> void:
	clock += delta
	wolf.position.y = 470.0 + sin(clock * 2.0) * 6.0   # idle bob


func _refresh_labels() -> void:
	for b in buttons:
		b.text = "> %s <" % labels[b] if b.has_focus() else labels[b]


func _unhandled_input(event: InputEvent) -> void:
	if busy:
		return
	if event.is_action_pressed("move_up"):
		_move_focus(-1)
	elif event.is_action_pressed("move_down"):
		_move_focus(1)
	elif event.is_action_pressed("interact"):
		var focused := get_viewport().gui_get_focus_owner()
		if focused is Button:
			(focused as Button).pressed.emit()


func _move_focus(step: int) -> void:
	var i := buttons.find(get_viewport().gui_get_focus_owner())
	buttons[wrapi(i + step, 0, buttons.size())].grab_focus()


func _on_play() -> void:
	if busy:
		return
	busy = true
	var t := create_tween()
	t.tween_property(fade, "color:a", 1.0, fade_time)
	await t.finished
	get_tree().change_scene_to_file(first_level)


func _on_exit() -> void:
	if busy:
		return
	busy = true
	var t := create_tween()
	t.tween_property(fade, "color:a", 1.0, fade_time * 0.6)
	await t.finished
	get_tree().quit()
