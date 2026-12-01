class_name MeldView
extends HBoxContainer
## ui/components/meld_view.gd
## Pinta una jugada de la mesa y avisa cuando se hace clic sobre ella.

signal meld_clicked(meld_id: StringName)

@export var card_scene: PackedScene = preload("res://ui/components/card_view.tscn")
@export var card_size: Vector2 = Vector2(64, 92)

var meld_id: StringName = &""
var _selected: bool = false


func show_meld(meld_data: Dictionary) -> void:
	clear_meld()
	meld_id = StringName(str(meld_data.get("id", "")))
	mouse_filter = Control.MOUSE_FILTER_STOP

	for raw_card in meld_data.get("cards", []):
		if not (raw_card is Dictionary):
			continue
		var card_data: Dictionary = raw_card
		var card_id := StringName(str(card_data.get("instance_id", "")))
		var node: CardView = card_scene.instantiate()
		add_child(node)
		node.custom_minimum_size = card_size
		node.setup(card_id, CardArt.front_texture(card_data), true)
		node.tooltip_text = str(card_data.get("short_label", String(card_id)))
		node.clicked.connect(_on_card_clicked)


func clear_meld() -> void:
	meld_id = &""
	for child in get_children():
		child.queue_free()


func set_selected(value: bool) -> void:
	_selected = value
	modulate = Color(1.18, 1.18, 1.18) if value else Color.WHITE


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		meld_clicked.emit(meld_id)


func _on_card_clicked(_card_id: StringName) -> void:
	meld_clicked.emit(meld_id)
