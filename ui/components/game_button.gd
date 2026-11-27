class_name GameButton
extends TextureButton

const HOVER_MODULATE := Color(1.18, 1.12, 1.0, 1.0)
const PRESSED_MODULATE := Color(0.85, 0.82, 0.75, 1.0)

@onready var label: Label = $Label

var _hover_tween: Tween
var _click_sound: AudioStream

func _ready() -> void:
	mouse_entered.connect(_on_mouse_entered)
	mouse_exited.connect(_on_mouse_exited)
	button_down.connect(_on_button_down)
	button_up.connect(_on_button_up)

func setup(texture: Texture2D, text: String = "", text_color: Color = Color.WHITE, click_sound: AudioStream = null) -> void:
	_click_sound = click_sound
	texture_normal = texture
	texture_hover = texture
	texture_pressed = texture
	texture_focused = texture

	label.text = text
	label.visible = not text.is_empty()
	label.add_theme_color_override("font_color", text_color)
	label.add_theme_color_override("font_shadow_color", Color(0.08, 0.04, 0.02, 0.9))
	label.add_theme_color_override("font_outline_color", Color(0.18, 0.1, 0.04, 0.9))
	label.add_theme_constant_override("shadow_offset_x", 2)
	label.add_theme_constant_override("shadow_offset_y", 2)
	label.add_theme_constant_override("outline_size", 1)

	if label.visible:
		tooltip_text = text

func _set_modulate(target: Color) -> void:
	if _hover_tween and _hover_tween.is_valid():
		_hover_tween.kill()
	_hover_tween = create_tween()
	_hover_tween.tween_property(self, "modulate", target, 0.12)

func _on_mouse_entered() -> void:
	_set_modulate(HOVER_MODULATE)

func _on_mouse_exited() -> void:
	_set_modulate(Color.WHITE)

func _on_button_down() -> void:
	if not disabled:
		AudioManager.play_sfx(_click_sound)
	_set_modulate(PRESSED_MODULATE)

func _on_button_up() -> void:
	if get_global_rect().has_point(get_global_mouse_position()):
		_set_modulate(HOVER_MODULATE)
	else:
		_set_modulate(Color.WHITE)
