extends Button
class_name GameButton

# Señal que avisa al resto del juego qué acción pidió el jugador
signal accion_solicitada(accion: String)

var accion_actual: String = ""


func _ready() -> void:
	# Conecta el clic del botón a la función _on_pressed
	pressed.connect(_on_pressed)
	# Estado inicial por defecto antes de que empiece tu turno
	establecer_deshabilitado("Esperando turno...")


# Cambia el texto, guarda la acción y activa o desactiva el botón
func configurar_accion(texto_boton: String, accion: String, habilitado: bool = true) -> void:
	text = texto_boton
	accion_actual = accion
	disabled = not habilitado


# Bloquea el botón cuando no es turno del jugador o no hay acción válida
func establecer_deshabilitado(texto_boton: String = "Esperando turno...") -> void:
	text = texto_boton
	accion_actual = ""
	disabled = true


# Estados típicos de turno para que otros scripts los llamen fácil
func modo_robar(habilitado: bool = true) -> void:
	configurar_accion("Robar carta", "robar", habilitado)


func modo_bajar_jugada(habilitado: bool = true) -> void:
	configurar_accion("Bajar jugada", "bajar_jugada", habilitado)


func modo_descartar(habilitado: bool = true) -> void:
	configurar_accion("Descartar", "descartar", habilitado)


func _on_pressed() -> void:
	if disabled or accion_actual == "":
		return
	print("Botón presionado -> Acción enviada: ", accion_actual)
	accion_solicitada.emit(accion_actual)