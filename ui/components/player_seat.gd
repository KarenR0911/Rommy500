extends Control


@onready var name_label: Label = $MarginContainer/VBoxContainer/HeaderRow/NameLabel
@onready var turn_label: Label = $MarginContainer/VBoxContainer/HeaderRow/TurnLabel

@onready var card_count_label: Label = $MarginContainer/VBoxContainer/StackRow/CardCountLabel
@onready var score_label: Label = $MarginContainer/VBoxContainer/StackRow/ScoreLabel

func set_player_name(player_name: String) -> void:
	name_label.text = player_name


func set_cards(card_count: int) -> void:
	card_count_label.text = "Cartas: %d" % card_count


func set_score(score: int) -> void:
	score_label.text = "Puntos: %d" % score


func set_turn(is_turn: bool) -> void:
	turn_label.visible = is_turn


func _ready() -> void:
	turn_label.hide()
