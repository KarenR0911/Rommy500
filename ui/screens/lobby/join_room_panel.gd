extends Control

signal join_room_requested(room_code: String)
signal refresh_rooms_requested
signal back_requested

@onready var room_code_input: LineEdit = %RoomCodeInput
@onready var join_button: Button = %JoinButton
@onready var refresh_button: Button = %RefreshButton
@onready var back_button: Button = %BackButton

func _ready() -> void:
	if join_button:
		join_button.pressed.connect(_on_join_pressed)
	if refresh_button:
		refresh_button.pressed.connect(_on_refresh_pressed)
	if back_button:
		back_button.pressed.connect(_on_back_pressed)

func _on_join_pressed() -> void:
	var code := room_code_input.text.strip_edges().to_upper() if room_code_input else ""
	if code.is_empty():
		push_warning("Ingresa un código de sala.")
		return
	join_room_requested.emit(code)

func _on_refresh_pressed() -> void:
	refresh_rooms_requested.emit()

func _on_back_pressed() -> void:
	back_requested.emit()