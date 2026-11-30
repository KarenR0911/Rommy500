class_name CommandPassTurn
extends Command
##
## Registra que un jugador rechaza la opción de compra del descarte durante la
## ventana de robo/subasta (`PHASE_DRAW`) o cede su oportunidad en la secuencia.
##
## Al ejecutarse:
## - Verifica que haya una ronda activa en curso (`STATUS_PLAYING`) y que el
##   jugador exista y pueda jugar (`PlayerState.can_play()`).
## - Si el motivo es rechazo de compra (`&"discard_rejected"`), exige que la ronda
##   siga en `PHASE_DRAW` y que no sea el jugador del turno actual (quien toma
##   gratis con `CommandTakeDiscard`).
## - Si es cesión de turno (`&"yield_turn"`), exige turno activo (`MatchState.can_act`)
##   y avanza la secuencia con `RoundState.next_turn(state.playable_ids())`.
## - Reporta el evento de dominio correspondiente hacia `RulesEngine` / `MatchService`.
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
		if round_state.phase != RoundState.PHASE_DRAW:
			result_message = "La ventana de compra del descarte ya cerró."
			return false
		if round_state.current_player_id() == player_id:
			result_message = "Es tu turno; debes robar del mazo o tomar el descarte."
			return false
		return true

	if not state.can_act(player_id):
		result_message = "No es tu turno para ceder el paso."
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
		var next_player_id := round_state.next_turn(state.playable_ids())
		result_data["next_player_id"] = next_player_id
		generated_events.append(Events.create(Events.TURN_CHANGED, {
			"previous_player_id": player_id,
			"current_player_id": next_player_id,
			"phase": round_state.phase,
			"reason": String(reason),
		}))
	else:
		generated_events.append(Events.create(&"DISCARD_PASS", {
			"player_id": player_id,
			"reason": String(reason),
		}))

	return true