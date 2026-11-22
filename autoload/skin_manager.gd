extends Node

var skin: SkinData

func _ready() -> void:
	var path := "res://skins/%s/skin.tres" % GameConfig.SKIN
	skin = load(path)
	if skin == null:
		push_error("No se encontró la piel: " + path)
	else:
		print("Piel cargada: ", skin.id)
