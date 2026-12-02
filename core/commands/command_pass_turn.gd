class_name CommandPassTurn
extends Command
##
## Dos formas de "pasar":
## - `REASON_DISCARD_REJECTED`: el jugador al que se le está preguntando (cabeza de
##   `RoundState.purchase_queue`, durante `PHASE_PURCHASE`) rechaza comprar el descarte.
##   Se le avisa entonces al siguiente en orden de turno; si ya no queda nadie, la ventana
##   se cierra y el jugador en turno sigue su turno (`PHASE_ACTION`).
## - `REASON_YIELD_TURN`: el jugador en turno cede el turno sin descartar. Solo se
##   permite después de robar (`PHASE_ACTION`), en Rommy 500 / duelo final y solo si
##   `RulesConfig.all_at_once_allows_discard` es false (por defecto en Rommy 500 se
##   descarta normalmente, así que ceder el turno no se usa).
##
## Al ejecutarse reporta `Events.DISCARD_PASSED` (seguido de `Events.PURCHASE_OFFERED` para el
## siguiente, o de `Events.PURCHASE_CLOSED` si era el último) o, al ceder el turno, los eventos de
## `RulesEngine.end_turn` (`Events.TURN_CHANGED`, o el fin de ronda si nadie puede jugar).
##
## Trabaja sobre `MatchState`, `RoundState` y `PlayerState`.

const REASON_DISCARD_REJECTED: StringName = &"discard_rejected"
const REASON_YIELD_TURN: StringName = &"yield_turn"

var reason: StringName = REASON_DISCARD_REJECTED


func _init(p_player_id: int = -1, p_reason: StringName = REASON_DISCARD_REJECTED) -> void:
	super._init(p_player_id)
	reason = p_reason


# --- Validación ---

func can_execute(state: MatchState) -> bool:
	if state == null or state.current_round == null or state.status != MatchState.STATUS_PLAYING:
		result_message = "No hay una ronda activa en la partida."
		return false

	var player := state.player_by_id(player_id)
	if player == null or not player.can_play():
		result_message = "El jugador no está activo en la partida."
		return false

	var round_state := state.current_round
	if reason == REASON_DISCARD_REJECTED:
		if round_state.phase != RoundState.PHASE_PURCHASE:
			result_message = "No hay una compra del descarte abierta."
			return false
		if round_state.current_player_id() == player_id:
			result_message = "Es tu turno; el aviso de compra es para los demás jugadores."
			return false
		if round_state.purchase_current_id() != player_id:
			result_message = "Todavía no te toca decidir la compra: se pregunta a los jugadores uno por uno, en orden de turno."
			return false
		return true

	if reason != REASON_YIELD_TURN:
		result_message = "Motivo de pase desconocido."
		return false

	if not state.can_act(player_id):
		result_message = "No es tu turno para ceder el paso."
		return false
	if round_state.phase != RoundState.PHASE_ACTION:
		result_message = "Primero debes robar una carta."
		return false
	if not rules().is_all_at_once(state) or rules().config.all_at_once_allows_discard:
		result_message = "Para terminar tu turno debes descartar una carta."
		return false

	return true


# --- Ejecución ---

func execute(state: MatchState) -> bool:
	generated_events.clear()
	if not can_execute(state):
		return false

	var round_state := state.current_round
	var player := state.player_by_id(player_id)

	executed = true
	result_data = {
		"reason": String(reason),
	}
	result_message = "%s pasó su opción." % player.name

	if reason == REASON_YIELD_TURN:
		generated_events.append_array(rules().end_turn(state))
		result_data["next_player_id"] = round_state.current_player_id()
	else:
		round_state.discard_passed_ids.append(player_id)
		generated_events.append(Events.create(Events.DISCARD_PASSED, {
			"player_id": player_id,
			"reason": String(reason),
		}))
		# Pregunta al siguiente en orden de turno o, si era el último, cierra la ventana de compra
		generated_events.append_array(rules().advance_purchase(state))
		result_data["next_purchase_player_id"] = round_state.purchase_current_id()

	return true
