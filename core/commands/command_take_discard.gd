class_name CommandTakeDiscard
extends Command
##
## Resuelve el robo gratuito desde el pozo de descarte al iniciar el turno.
## Solo se permite mientras la ronda está en fase de robo (`PHASE_DRAW`).
##
## Al ejecutarse:
## - Saca la carta superior del descarte (`DeckState`) y la mueve a la mano del jugador.
## - Guarda su `instance_id` en `RoundState.taken_discard_id` para evitar que la
##   descarte en este mismo turno.
## - Cambia la fase a `PHASE_ACTION` y reporta el evento `Events.DISCARD_TAKEN`.
##
## Trabaja sobre `MatchState`, `RoundState`, `PlayerState`, `DeckState` y `CardInstance`.

## Eventos generados al aplicar el comando (leídos por el motor tras ejecutar).
var generated_events: Array[Dictionary] = []


# --- Validación ---

func can_execute(state: MatchState) -> bool:
	if state == null or state.current_round == null:
		result_message = "No hay una ronda activa en la partida."
		return false

	if not state.can_act(player_id):
		result_message = "No es tu turno o no puedes actuar en este momento."
		return false

	var round_state := state.current_round
	if round_state.phase != RoundState.PHASE_DRAW:
		result_message = "Solo puedes tomar del descarte durante la fase de robo."
		return false

	if round_state.deck == null or round_state.deck.discard_pile.is_empty():
		result_message = "El pozo de descarte está vacío."
		return false

	return true


# --- Ejecución ---

func execute(state: MatchState) -> bool:
	generated_events.clear()
	if not can_execute(state):
		return false

	var round_state := state.current_round
	var player := state.player_by_id(player_id)
	var card := round_state.deck.take_discard()

	# Transfiere la carta física a la mano del jugador
	card.move_to(CardInstance.ZONE_HAND, player_id)
	player.add_card(card)

	# Bloquea su descarte inmediato y habilita la fase de acción
	round_state.taken_discard_id = card.instance_id
	round_state.phase = RoundState.PHASE_ACTION

	var card_view := card.to_view()
	var card_label: String = card_view.get("short_label", String(card.instance_id))

	executed = true
	result_data = {
		"card": card,
		"instance_id": card.instance_id,
		"card_view": card_view,
	}
	result_message = "%s tomó %s del descarte." % [player.name, card_label]

	generated_events.append(Events.create(Events.DISCARD_TAKEN, {
		"player_id": player_id,
		"card": card_view,
	}))
	return true