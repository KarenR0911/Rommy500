class_name CardView
extends Control
## ui/components/card_view.gd + card_view.tscn
## RESUMEN: Muestra una carta (frente o reverso), marca si está seleccionada y avisa del clic.
## No conoce reglas ni skins: recibe el id, la textura y si está boca arriba.
## La textura la entrega quien lo usa (HandView / MeldView, con CardArtSet).

signal clicked(card_id: StringName)
signal double_clicked(card_id: StringName)

var card_id: StringName = &""
var selected: bool = false
var face_up: bool = true
## Imagen que se ve ahora: el frente si está boca arriba, el reverso si no.
var texture_rect: TextureRect

var _texture: Texture2D = null

@onready var card_front: Control = $CardFront
@onready var card_back: TextureRect = $CardBack
@onready var front_art: TextureRect = $CardFront/FrontArt
@onready var selection_border: Control = $SelectionBorder


func _ready() -> void:
	_refresh_visuals()


## Configura la carta. Se puede llamar antes o después de agregarla al árbol.
func setup(p_card_id: StringName, texture: Texture2D, p_face_up: bool = true) -> void:
	card_id = p_card_id
	face_up = p_face_up
	_texture = texture
	if is_node_ready():
		_refresh_visuals()


func set_selected(value: bool) -> void:
	selected = value
	if is_node_ready():
		_refresh_visuals()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		if event.double_click:
			double_clicked.emit(card_id)
		else:
			clicked.emit(card_id)


# Muestra el frente o el reverso, aplica la textura y el borde de selección
func _refresh_visuals() -> void:
	card_front.visible = face_up
	card_back.visible = not face_up
	selection_border.visible = selected
	texture_rect = front_art if face_up else card_back
	texture_rect.texture = _texture