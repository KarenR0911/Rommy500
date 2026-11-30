class_name CommandDiscardCard
extends Command
##
## Descarta 1 carta de la mano al pozo de descarte durante `PHASE_ACTION` para
## cerrar el turno, o finaliza la ronda si el jugador se queda con 0 cartas.
##
## Al ejecutarse:
## - Verifica turno activo, fase `PHASE_ACTION`, posesión de la carta y que no
##   coincida con `RoundState.taken_discard_id` (`CANNOT_DISCARD_TAKEN`).
## - Extrae la carta de `PlayerState.hand`, cambia su zona a `CardInstance.ZONE_DISCARD`
##   y la deposita en `DeckState` mediante `DeckState.discard()`.
## - Si el jugador queda con 0 cartas, marca `is_round_close = true` y pasa la ronda
##   a `RoundState.PHASE_ROUND_END`; de lo contrario avanza el turno con
##   `RoundState.next_turn(state.playable_ids())`.
##
## Trabaja sobre `MatchState`, `RoundState`, `PlayerState`, `DeckState` y `CardInstance`.

var card_id: StringName = &""
var is_round_close: bool = false


func _init(p_player_id: int = -1, p_card_id: StringName = &"") -> void:
	super._init(p_player_id)
	card_id = p_card_id


# --- Validación ---

func can_execute(state: MatchState) -> bool:
	if state == null or state.current_round == null or state.status != MatchState.STATUS_PLAYING:
		result_message = "No hay una ronda activa en la partida."
		return false

	if not state.can_act(player_id):
		result_message = "No es tu turno para descartar."
		return false

	var round_state := state.current_round
	if round_state.phase != RoundState.PHASE_ACTION:
		result_message = "Debes robar una carta antes de descartar."
		return false

	if round_state.deck == null:
		result_message = "No hay mazo activo en la ronda."
		return false

	if card_id == &"" or _find_in_hand(state.player_by_id(player_id), card_id) == null:
		result_message = "La carta seleccionada no está en tu mano."
		return false

	# Regla CANNOT_DISCARD_TAKEN: no se puede botar la misma carta tomada del descarte ese turno
	if round_state.taken_discard_id != &"" and round_state.taken_discard_id == card_id:
		result_message = "No puedes descartar la misma carta que acabas de tomar del descarte."
		return false

	return true


# --- Ejecución ---

func execute(state: MatchState) -> bool:
	generated_events.clear()
	if not can_execute(state):
		return false

	var round_state := state.current_round
	var player := state.player_by_id(player_id)

	var discarded_card := player.remove_card(card_id)
	discarded_card.move_to(CardInstance.ZONE_DISCARD, -1)
	round_state.deck.discard(discarded_card)

	var card_view := discarded_card.to_view()
	var card_label: String = card_view.get("short_label", String(card_id))

	is_round_close = player.hand.is_empty()
	executed = true
	result_data = {
		"card": discarded_card,
		"instance_id": card_id,
		"card_view": card_view,
		"is_round_close": is_round_close,
	}

	generated_events.append(Events.create(Events.CARD_DISCARDED, {
		"player_id": player_id,
		"card": card_view,
		"hand_size": player.hand.size(),
		"discard_count": round_state.deck.discard_count(),
	}))

	if is_round_close:
		round_state.taken_discard_id = &""
		round_state.phase = RoundState.PHASE_ROUND_END
		result_message = "¡%s descartó %s y CERRÓ LA RONDA!" % [player.name, card_label]

		generated_events.append(Events.create(Events.ROUND_ENDED, {
			"winner_id": player_id,
			"round_number": round_state.number,
			"reason": &"EMPTY_HAND",
		}))
	else:
		var next_player_id := round_state.next_turn(state.playable_ids())
		result_message = "%s descartó %s." % [player.name, card_label]

		generated_events.append(Events.create(Events.TURN_CHANGED, {
			"previous_player_id": player_id,
			"current_player_id": next_player_id,
			"phase": round_state.phase,
		}))

	return true


# --- Helpers internos ---

func _find_in_hand(player: PlayerState, instance_id: StringName) -> CardInstance:
	if player == null:
		return null
	for card in player.hand:
		if card.instance_id == instance_id:
			return card
	return null