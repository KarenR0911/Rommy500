class_name Command
extends RefCounted
##
## Clase base para todas las acciones ejecutables en una partida de Rummy Continental.
## Encapsula la validación de reglas, la ejecución sobre `MatchState`, los eventos
## generados y los datos de salida para el motor o la red.
##
## Sirve como contrato común para todos los comandos concretos (`CommandTakeDiscard`,
## `CommandDrawCard`, `CommandPlayMelds`, `CommandDiscardCard`, etc.).

var player_id: int = -1
var executed: bool = false
var result_message: String = ""
var result_data: Dictionary = {}
var generated_events: Array[Dictionary] = []


func _init(p_player_id: int = -1) -> void:
	player_id = p_player_id


# --- Validación ---

## Verifica si el comando cumple todas las reglas para ejecutarse en el estado actual.
func can_execute(_state: MatchState) -> bool:
	return false


# --- Ejecución ---

## Ejecuta la acción sobre el estado de la partida. Devuelve true si tuvo éxito.
func execute(state: MatchState) -> bool:
	generated_events.clear()
	if not can_execute(state):
		return false
	executed = true
	return true


# --- Serialización ---

## Devuelve el identificador lógico del comando para logs, replay o red.
func command_type() -> StringName:
	var script_res: Script = get_script()
	if script_res != null and script_res.get_global_name() != &"":
		return script_res.get_global_name()
	return StringName(get_class())


## Serializa el comando (útil para historial, repeticiones o multijugador en red).
func to_dict() -> Dictionary:
	return {
		"type": String(command_type()),
		"player_id": player_id,
		"executed": executed,
		"message": result_message,
		"data": result_data,
	}