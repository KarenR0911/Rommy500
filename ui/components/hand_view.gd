class_name HandView
extends HBoxContainer

signal seleccion_cambiada(cartas_seleccionadas: Array)

@export var escena_carta: PackedScene

var cartas_en_mano: Array = []
var cartas_seleccionadas: Array = []

func actualizar_mano(datos_cartas: Array) -> void:
	limpiar_mano()
	cartas_en_mano = datos_cartas
	
	for dato_carta in datos_cartas:
		if escena_carta:
			var carta_nodo = escena_carta.instantiate()
			add_child(carta_nodo)
			if carta_nodo.has_method("configurar"):
				carta_nodo.configurar(dato_carta)
			if carta_nodo.has_signal("carta_presionada"):
				carta_nodo.carta_presionada.connect(_al_presionar_carta)

func limpiar_mano() -> void:
	cartas_seleccionadas.clear()
	for hijo in get_children():
		hijo.queue_free()

func _al_presionar_carta(carta_nodo) -> void:
	if carta_nodo in cartas_seleccionadas:
		cartas_seleccionadas.erase(carta_nodo)
	else:
		cartas_seleccionadas.append(carta_nodo)
	seleccion_cambiada.emit(cartas_seleccionadas)
	