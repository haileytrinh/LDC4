extends AnimatedSprite2D
## Sleeping pigs loop their "Big" / "Small" animation (lying down, snoring).
## wake_up() switches to the matching "<name>_Awake" animation (standing up).

func _ready() -> void:
	add_to_group("pigs")
	speed_scale = 0.6   # slow, sleepy breathing
	play()


## Pass a world position to make the pig turn and face it (the pig art faces right).
func wake_up(look_at_pos := Vector2.INF) -> void:
	var awake := StringName(String(animation).trim_suffix("_Awake") + "_Awake")
	speed_scale = 1.0
	if sprite_frames.has_animation(awake):
		play(awake)
	if look_at_pos != Vector2.INF:
		flip_h = look_at_pos.x < global_position.x
