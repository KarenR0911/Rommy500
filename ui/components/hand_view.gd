class_name HandView
extends HBoxContainer
## ui/components/hand_view.gd
## Muestra la mano del jugador en turno y mantiene la selección local.
## No conoce reglas: solo devuelve los instance_id que la mesa quiera usar.

signal selection_changed(selected_ids: Array)

@export var card_scene: PackedScene = preload("res://ui/components/card_view.tscn")
@export var card_size: Vector2 = Vector2(86, 122)

var _card_nodes: Dictionary = {}
var _selected_ids: Array[StringName] = []


func show_hand(cards: Array) -> void:
	clear_hand()
	for raw_card in cards:
		if not (raw_card is Dictionary):
			continue
		var card_data: Dictionary = raw_card
		var card_id := StringName(str(card_data.get("instance_id", "")))
		if card_id == &"":
			continue

		var node: CardView = card_scene.instantiate()
		add_child(node)
		node.custom_minimum_size = card_size
		node.setup(card_id, CardArt.front_texture(card_data), true)
		node.tooltip_text = str(card_data.get("short_label", String(card_id)))
		node.clicked.connect(_on_card_clicked)
		_card_nodes[card_id] = node


func clear_hand() -> void:
	_card_nodes.clear()
	_selected_ids.clear()
	for child in get_children():
		child.queue_free()


func clear_selection() -> void:
	_selected_ids.clear()
	for node in _card_nodes.values():
		if node != null:
			node.set_selected(false)
	_emit_selection()


func selected_ids() -> Array[StringName]:
	return _selected_ids.duplicate()


func _on_card_clicked(card_id: StringName) -> void:
	if _selected_ids.has(card_id):
		_selected_ids.erase(card_id)
	else:
		_selected_ids.append(card_id)

	var node: CardView = _card_nodes.get(card_id, null)
	if node != null:
		node.set_selected(_selected_ids.has(card_id))
	_emit_selection()


func _emit_selection() -> void:
	selection_changed.emit(_selected_ids.duplicate())
