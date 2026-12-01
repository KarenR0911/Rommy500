extends Control

signal room_created(room_config: Dictionary)
signal back_requested

@onready var room_name_input: LineEdit = %RoomNameInput
@onready var target_score_spin: SpinBox = %TargetScoreSpin
@onready var create_button: Button = %CreateButton
@onready var back_button: Button = %BackButton

func _ready() -> void:
	if target_score_spin and target_score_spin.value <= 0:
		target_score_spin.value = 500
	if create_button:
		create_button.pressed.connect(_on_create_pressed)
	if back_button:
		back_button.pressed.connect(_on_back_pressed)

func _on_create_pressed() -> void:
	var room_name := room_name_input.text.strip_edges() if room_name_input else "Sala Rommy 500"
	if room_name.is_empty():
		room_name = "Sala Rommy 500"

	var config := {
		"room_name": room_name,
		"target_score": int(target_score_spin.value) if target_score_spin else 500,
		"max_players": 4
	}
	room_created.emit(config)

func _on_back_pressed() -> void:
	back_requested.emit()