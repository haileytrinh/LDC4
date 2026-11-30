extends Node2D
## A hay stack / wood pile. Unlit it is a dim, harmless prop so the player can see what a
## lantern will light. While burning, its Blocker stops hunters and the wolf and blocks sight.
## When the burn timer ends the bale is gone for good (until the level respawns) and only
## its shadow is left on the ground.
## Needs a child StaticBody2D named "Blocker" with a CollisionShape2D inside it.
## Optional children: Sprite2D, PointLight2D named "Light", CPUParticles2D named "Flames".

@export var burn_time := 12.0
## Size of the blocking rectangle in pixels. Ignored when "Fit To Sprite" is on and the
## sprite uses real art (Stretch Sprite off).
@export var block_size := Vector2(100, 100)
## Placeholder art: stretch the sprite to fill block_size. Turn off once you use real art.
@export var stretch_sprite := true
## With real pixel art (stretch_sprite off), the sprite scale
@export var art_scale := 4.0
## Size the flames, glow and blocker from the sprite's visible pixels (real art only)
@export var fit_to_sprite := true
@export var unlit_color := Color(0.85, 0.8, 0.75, 1.0)
@export var lit_color := Color(1.3, 0.85, 0.55, 1.0)

@export_group("After the burn")
## The bale disappears when the timer ends (comes back on respawn)
@export var vanish_when_burnt := true
## Seconds the last bit of the sprite takes to fade out at the end
@export var vanish_fade := 0.6
## Shadow left on the ground. Drawn under the bale all the time, so it is all that remains.
@export var leave_shadow := true
@export var shadow_texture: Texture2D = preload("res://Pixel Crawler - Free Pack/Environment/Props/Static/Shadows.png")
## The wide oval in the Pixel Crawler Shadows sheet (x, y, w, h in the source image)
@export var shadow_region := Rect2(0, 48, 80, 32)
## How much wider than the sprite the shadow is
@export var shadow_width_ratio := 1.1
## The pack's shadows are very faint. 2 layers is about right under the night tint.
@export_range(1, 4) var shadow_layers := 2

const LIGHT_ENERGY := 1.4

const BURN_SHADER := """
shader_type canvas_item;
// burn: 0 = fresh, 1 = completely gone. Works per pixel, so only real sprite pixels burn.
uniform float burn : hint_range(0.0, 1.0) = 0.0;
uniform float flicker = 0.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	vec4 c = texture(TEXTURE, UV) * COLOR;
	vec2 cell = floor(UV / TEXTURE_PIXEL_SIZE);
	// Spread the burn across the whole sprite using a little noise plus a left-to-right sweep
	float n = hash(cell) * 0.6 + hash(floor(cell * 0.5) + 7.0) * 0.4;
	float d = n - burn;
	c.rgb *= mix(1.0, 0.45, burn);              // charring
	if (d < 0.0) {
		c.a = 0.0;                              // burnt away
	} else if (d < 0.14) {
		float e = 1.0 - d / 0.14;              // glowing ember rim
		c.rgb = mix(c.rgb, vec3(1.6, 0.7, 0.15), e * (0.75 + 0.25 * flicker));
	}
	COLOR = c;
}
"""

@onready var blocker_shape: CollisionShape2D = $Blocker/CollisionShape2D
@onready var light: PointLight2D = get_node_or_null("Light")
@onready var flames: CPUParticles2D = get_node_or_null("Flames")
@onready var sprite: Sprite2D = get_node_or_null("Sprite2D")

var burning := false
var consumed := false     # burnt out: bale gone, only the shadow remains
var token := 0            # invalidates old burn timers after a reset or re-ignite
var fade := 1.0           # 1 -> 0.3 across the burn
var burn_amount := 0.0    # 0 -> 1 across the burn (drives the shader)
var burn_tween: Tween
var vanish_tween: Tween
var visible_rect := Rect2(-50, -50, 100, 100)   # the visible sprite, in this node's space
var burn_material: ShaderMaterial


func _ready() -> void:
	add_to_group("resettable")
	_setup_sprite()
	_setup_blocker()
	_setup_flames()
	_setup_light()
	_setup_shadow()
	_set_burning(false)


# setup ------------------------------------------------------------------

func _setup_sprite() -> void:
	if sprite == null or sprite.texture == null:
		visible_rect = Rect2(-block_size * 0.5, block_size)
		return
	var tex_size := sprite.texture.get_size()
	if stretch_sprite:
		sprite.scale = block_size / tex_size
		visible_rect = Rect2(sprite.position - block_size * 0.5, block_size)
	else:
		sprite.scale = Vector2.ONE * art_scale
		# Trim the transparent border so effects match what you actually see
		var used := Rect2i(Vector2i.ZERO, Vector2i(tex_size))
		var img := sprite.texture.get_image()
		if img != null and fit_to_sprite:
			used = img.get_used_rect()
		var top_left := (Vector2(used.position) - tex_size * 0.5) * sprite.scale
		visible_rect = Rect2(sprite.position + top_left, Vector2(used.size) * sprite.scale)
		if fit_to_sprite:
			block_size = visible_rect.size
	# Burn shader: dissolves the sprite pixel by pixel
	burn_material = ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = BURN_SHADER
	burn_material.shader = sh
	sprite.material = burn_material


func _setup_blocker() -> void:
	# Every Fire gets its own shape so instances can have different sizes
	var rect := RectangleShape2D.new()
	rect.size = visible_rect.size
	blocker_shape.shape = rect
	blocker_shape.scale = Vector2.ONE
	blocker_shape.position = visible_rect.get_center()


func _setup_flames() -> void:
	if flames == null:
		return
	# The old scene scaled the node by ~30x, which made huge blurry blobs in a small box.
	flames.scale = Vector2.ONE
	flames.position = visible_rect.get_center()
	flames.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	# Cover the whole visible sprite, edge to edge
	flames.emission_rect_extents = visible_rect.size * 0.5
	flames.amount = clampi(int(visible_rect.size.x * visible_rect.size.y / 120.0), 30, 300)
	flames.lifetime = 0.9
	flames.explosiveness = 0.0
	flames.randomness = 0.6
	flames.direction = Vector2(0, -1)
	flames.spread = 25.0
	flames.gravity = Vector2(0, -50)
	flames.initial_velocity_min = 10.0
	flames.initial_velocity_max = 40.0
	flames.scale_amount_min = 3.0
	flames.scale_amount_max = 7.0
	flames.z_index = 1
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.35, 0.75, 1.0])
	grad.colors = PackedColorArray([
		Color(1.0, 0.95, 0.5, 0.0),
		Color(1.0, 0.7, 0.2, 0.9),
		Color(0.9, 0.25, 0.05, 0.6),
		Color(0.2, 0.05, 0.02, 0.0),
	])
	flames.color = Color.WHITE
	flames.color_ramp = grad
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	mat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	flames.material = mat


func _setup_light() -> void:
	if light == null:
		return
	# The old light used a linear gradient, which draws as a square. Use a round one.
	var g := Gradient.new()
	g.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0)])
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 256
	tex.height = 256
	light.texture = tex
	light.position = visible_rect.get_center()
	var longest := maxf(visible_rect.size.x, visible_rect.size.y)
	light.texture_scale = longest / 256.0 * 2.2
	light.scale = Vector2(1.0, clampf(visible_rect.size.y / visible_rect.size.x * 1.6, 0.5, 1.0))
	light.energy = 0.0


func _setup_shadow() -> void:
	if not leave_shadow or shadow_texture == null:
		return
	var width := visible_rect.size.x * shadow_width_ratio
	var s := width / shadow_region.size.x
	for i in shadow_layers:
		var sh := Sprite2D.new()
		sh.name = "Shadow%d" % i
		sh.texture = shadow_texture
		sh.region_enabled = true
		sh.region_rect = shadow_region
		sh.scale = Vector2.ONE * s
		# Sit it on the ground at the bottom of the bale
		sh.position = Vector2(visible_rect.get_center().x, visible_rect.end.y - shadow_region.size.y * s * 0.3)
		sh.z_index = -1
		sh.light_mask = 0   # lamps and fire light should not brighten the shadow
		add_child(sh)
		move_child(sh, 0)


# runtime -----------------------------------------------------------------

func _process(_delta: float) -> void:
	var t := Time.get_ticks_msec() / 1000.0
	if burning:
		if light:
			light.energy = LIGHT_ENERGY * fade * (1.0 + 0.10 * sin(t * 11.0) + 0.06 * sin(t * 27.0))
		if burn_material:
			burn_material.set_shader_parameter("burn", burn_amount)
			burn_material.set_shader_parameter("flicker", 0.5 + 0.5 * sin(t * 13.0))


func ignite() -> void:
	if burning or consumed:
		return
	_set_burning(true)
	# TODO: play fire crackle sound here
	token += 1
	var my_token := token
	await get_tree().create_timer(burn_time, false).timeout
	if my_token == token:
		_finish_burn()


## Called by the level on respawn.
func reset() -> void:
	token += 1
	if vanish_tween:
		vanish_tween.kill()
	consumed = false
	_set_burning(false)


func _finish_burn() -> void:
	if not vanish_when_burnt:
		_set_burning(false)
		return
	consumed = true
	burning = false
	if burn_tween:
		burn_tween.kill()
	if flames:
		flames.emitting = false
	if light:
		light.energy = 0.0
	blocker_shape.set_deferred("disabled", true)
	# Fade out whatever specks of sprite are left, then hide it. The shadow stays.
	if sprite:
		if burn_material:
			burn_material.set_shader_parameter("burn", 1.0)
		vanish_tween = create_tween()
		vanish_tween.tween_property(sprite, "modulate:a", 0.0, vanish_fade)
		vanish_tween.tween_callback(sprite.hide)


func _set_burning(on: bool) -> void:
	burning = on
	if burn_tween:
		burn_tween.kill()
	fade = 1.0
	burn_amount = 0.0
	if sprite:
		sprite.show()
		sprite.modulate = lit_color if on else unlit_color
		if burn_material:
			burn_material.set_shader_parameter("burn", 0.0)
	if flames:
		flames.emitting = on
	if light and not on:
		light.energy = 0.0
	if on:
		burn_tween = create_tween().set_parallel(true)
		burn_tween.tween_property(self, "fade", 0.3, burn_time)
		# Stop just short of 1.0 so the sprite is still visible until the burn ends
		burn_tween.tween_property(self, "burn_amount", 0.9, burn_time)
	blocker_shape.set_deferred("disabled", not on)
