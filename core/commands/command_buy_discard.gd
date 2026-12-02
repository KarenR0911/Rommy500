class_name CommandBuyDiscard
extends Command
##
## Resuelve la compra de la carta superior del descarte. Solo existe cuando el jugador en
## turno robó del MAZO (no tomó el descarte): la ronda queda en `PHASE_PURCHASE` y se le
## pregunta a los demás, uno por uno en orden de turno. Quien compra (el primero que acepta)
## recibe la carta del descarte más 1 carta extra del mazo como castigo; la ventana se cierra
## y el jugador en turno continúa su turno (`PHASE_ACTION`).
##
## Al ejecutarse:
## - Verifica que el comprador esté activo, no sea el jugador en turno, que la ronda
##   esté en `PHASE_PURCHASE` y que `RulesEngine.can_buy_discard` lo permita (compra
##   activada y que sea a quien se le está preguntando ahora; los anteriores en el orden
##   ya rechazaron con `CommandPassTurn`).
## - Extrae la carta superior del descarte (`DeckState.take_discard`) y una carta de
##   castigo del mazo (`DeckState.draw`), y ambas pasan a la mano del comprador.
## - Si el robo de castigo recicló el descarte, reporta `Events.DECK_RECYCLED`.
## - Reporta `Events.CARD_PURCHASED` y cierra la ventana (`Events.PURCHASE_CLOSED`): ningún
##   otro jugador puede comprar en este turno.
##
## Trabaja sobre `MatchState`, `RoundState`, `PlayerState`, `DeckState` y `CardInstance`.


# --- Validación ---

func can_execute(state: MatchState) -> bool:
	if state == null or state.current_round == null or state.status != MatchState.STATUS_PLAYING:
		result_message = "No hay una ronda activa en la partida."
		return false

	var buyer := state.player_by_id(player_id)
	if buyer == null or not buyer.can_play():
		result_message = "El jugador no está activo para comprar."
		return false

	var round_state := state.current_round
	if round_state.phase != RoundState.PHASE_PURCHASE:
		result_message = "La compra del descarte solo se ofrece cuando el jugador en turno roba del mazo."
		return false

	# El jugador en turno la toma gratis con CommandTakeDiscard; no la compra
	if round_state.current_player_id() == player_id:
		result_message = "Es tu turno; puedes tomar el descarte gratis sin comprarlo."
		return false

	var deck := round_state.deck
	if deck == null or deck.discard_pile.is_empty():
		result_message = "No hay carta en el descarte para comprar."
		return false

	# Reglas de compra: opción activada y ser a quien se le está preguntando ahora
	var rules_check := rules().can_buy_discard(state, player_id, rules().has_purchase_permission(state, player_id))
	if not rules_check.ok:
		result_message = rules_check.message
		return false

	# Al quitar 1 carta del descarte para la compra, debe quedar al menos 1 carta
	# en el mazo (o >1 restantes en el descarte para reciclar) para el castigo
	if rules().penalty_cards_available(deck) <= 0:
		result_message = "No hay cartas en el mazo para cubrir el castigo de compra."
		return false

	return true


# --- Ejecución ---

func execute(state: MatchState) -> bool:
	generated_events.clear()
	if not can_execute(state):
		return false

	var round_state := state.current_round
	var deck := round_state.deck
	var buyer := state.player_by_id(player_id)

	# 1. Extrae primero la carta comprada del descarte
	var discard_card := deck.take_discard()

	# 2. Extrae la carta de castigo del mazo (reciclando si estaba vacío)
	var was_empty := deck.is_empty()
	var penalty_card := deck.draw()
	if penalty_card == null:
		# Si por alguna razón falló el robo de castigo, devuelve el descarte a su lugar
		deck.place_discard(discard_card)
		result_message = "No hay cartas en el mazo para cubrir el castigo de compra."
		return false

	if was_empty:
		generated_events.append(Events.create(Events.DECK_RECYCLED, {
			"draw_count": deck.draw_count(),
			"discard_count": deck.discard_count(),
		}))

	# 3. Ambas cartas pasan a la mano del comprador (add_card las marca como suyas)
	buyer.add_card(discard_card)
	buyer.add_card(penalty_card)

	var discard_view := discard_card.to_view()
	var penalty_view := penalty_card.to_view()
	var discard_label: String = discard_view.get("short_label", String(discard_card.instance_id))

	executed = true
	result_data = {
		"discard_card": discard_card,
		"penalty_card": penalty_card,
		"discard_view": discard_view,
		"penalty_view": penalty_view,
	}
	result_message = "¡%s compró %s (+1 carta extra del mazo)!" % [buyer.name, discard_label]
	result_data["turn_player_id"] = round_state.current_player_id()

	generated_events.append(Events.create(Events.CARD_PURCHASED, {
		"player_id": player_id,
		"discard_card": discard_view,
		"penalty_card": penalty_view,
		"draw_count": deck.draw_count(),
		"discard_count": deck.discard_count(),
	}))

	# Solo se compra una vez por turno: se cierra la ventana y el jugador en turno sigue (PHASE_ACTION)
	generated_events.append_array(rules().close_purchase_window(state, player_id))
	return true
