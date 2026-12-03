class_name CommandDrawCard
extends Command
##
## Resuelve el robo desde el mazo principal al iniciar el turno (fase `PHASE_DRAW`).
## Si el mazo de robo está vacío, `DeckState.draw()` recicla antes el pozo de descarte.
##
## Al ejecutarse:
## - Extrae la carta superior con `DeckState.draw()` y la agrega a la mano del jugador
##   (`PlayerState.add_card` la marca como suya en `ZONE_HAND`).
## - Si hubo reciclaje de descarte, reporta `Events.DECK_RECYCLED`.
## - Reporta `Events.CARD_DRAWN` y llama a `RulesEngine.open_purchase_window`: si se puede
##   comprar el descarte, la fase pasa a `PHASE_PURCHASE` (se avisa a los demás jugadores, uno
##   por uno en orden de turno, con `Events.PURCHASE_OFFERED`) y el jugador en turno sigue en
##   `PHASE_ACTION` cuando esa ventana se cierra; si no se puede comprar, pasa directo a `PHASE_ACTION`.
##
## Trabaja sobre `MatchState`, `RoundState`, `PlayerState`, `DeckState` y `CardInstance`.


# --- Validación ---

func can_execute(state: MatchState) -> bool:
	if state == null or state.current_round == null or state.status != MatchState.STATUS_PLAYING:
		result_message = "No hay una ronda activa en la partida."
		return false

	if not state.can_act(player_id):
		result_message = "No es tu turno o no puedes actuar en este momento."
		return false

	var round_state := state.current_round
	if round_state.phase != RoundState.PHASE_DRAW:
		result_message = "Solo puedes robar del mazo durante la fase de robo."
		return false

	var deck := round_state.deck
	if deck == null or (deck.is_empty() and deck.discard_count() <= 1):
		result_message = "No quedan cartas disponibles en el mazo."
		return false

	return true


# --- Ejecución ---

func execute(state: MatchState) -> bool:
	generated_events.clear()
	if not can_execute(state):
		return false

	var round_state := state.current_round
	var deck := round_state.deck
	var player := state.player_by_id(player_id)

	var was_empty := deck.is_empty()
	var card := deck.draw()
	if card == null:
		result_message = "No quedan cartas disponibles en el mazo."
		return false

	# Si el mazo estaba vacío y draw() logró sacar carta, el descarte se recicló
	if was_empty:
		generated_events.append(Events.create(Events.DECK_RECYCLED, {
			"draw_count": deck.draw_count(),
			"discard_count": deck.discard_count(),
		}))

	player.add_card(card)

	var card_view := card.to_view()
	var card_label: String = card_view.get("short_label", String(card.instance_id))

	executed = true
	result_data = {
		"card": card,
		"instance_id": card.instance_id,
		"card_view": card_view,
	}
	result_message = "%s robó %s del mazo." % [player.name, card_label]

	generated_events.append(Events.create(Events.CARD_DRAWN, {
		"player_id": player_id,
		"card": card_view,
		"draw_count": deck.draw_count(),
	}))

	# Robó del mazo (no tomó el descarte): se abre la ventana para que los demás lo compren
	# y, al cerrarse (o si no aplica), la fase queda en PHASE_ACTION.
	generated_events.append_array(rules().open_purchase_window(state))
	return true
