class_name MeldView
extends HBoxContainer

@export var escena_carta: PackedScene

var cartas_combinacion: Array = []

func mostrar_combinacion(datos_cartas: Array) -> void:
	limpiar_combinacion()
	cartas_combinacion = datos_cartas
	
	for dato_carta in datos_cartas:
		if escena_carta:
			var carta_nodo = escena_carta.instantiate()
			add_child(carta_nodo)
			if carta_nodo.has_method("configurar"):
				carta_nodo.configurar(dato_carta)

func agregar_carta(dato_carta) -> void:
	cartas_combinacion.append(dato_carta)
	if escena_carta:
		var carta_nodo = escena_carta.instantiate()
		add_child(carta_nodo)
		if carta_nodo.has_method("configurar"):
			carta_nodo.configurar(dato_carta)

func limpiar_combinacion() -> void:
	cartas_combinacion.clear()
	for hijo in get_children():
		hijo.queue_free()
