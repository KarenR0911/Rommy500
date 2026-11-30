class_name CommandMoveJoker
extends Command
##
## Reubica un comodín (`JOKER`) dentro de una seguidilla ya bajada en la mesa
## (`RoundState.table`), por ejemplo pasándolo del extremo izquierdo al derecho
## para habilitar otra extensión, respetando las reglas de As alto o bajo.
##
## Al ejecutarse:
## - Verifica turno activo, fase `PHASE_ACTION` y que el jugador ya esté bajado
##   (`PlayerState.is_down`).
## - Localiza el `Meld` en `RoundState.table` por `meld_id`, exige que sea una
##   seguidilla (`Meld.TYPE_STRAIGHT`) y verifica que tenga un comodín desplazable.
## - Desplaza el comodín al inicio o al final según `move_to_start` y valida la
##   secuencia resultante con `MeldValidator`.
## - Actualiza el orden y el `ace_mode` mediante `Meld.replace_cards()` y reporta
##   el evento correspondiente.
##
## Trabaja sobre `MatchState`, `RoundState`, `PlayerState`, `CardInstance`, `Meld` y `MeldValidator`.

var meld_id: StringName = &""
var move_to_start: bool = false
var joker_card_id: StringName = &""


func _init(
	p_player_id: int = -1,
	p_meld_id: StringName = &"",
	p_move_to_start: bool = false,
	p_joker_card_id: StringName = &""
) -> void:
	super._init(p_player_id)
	meld_id = p_meld_id
	move_to_start = p_move_to_start
	joker_card_id = p_joker_card_id


# --- Validación ---

func can_execute(state: MatchState) -> bool:
	if state == null or state.current_round == null or state.status != MatchState.STATUS_PLAYING:
		result_message = "No hay una ronda activa en la partida."
		return false

	if not state.can_act(player_id):
		result_message = "Solo puedes reubicar comodines durante tu turno tras robar."
		return false

	var round_state := state.current_round
	if round_state.phase != RoundState.PHASE_ACTION:
		result_message = "Solo puedes reubicar comodines durante la fase de acción."
		return false

	var player := state.player_by_id(player_id)
	if player == null or not player.is_down:
		result_message = "Debes haber bajado tu jugada de la ronda."
		return false

	var meld := round_state.meld_by_id(meld_id)
	if meld == null:
		result_message = "Jugada inválida o inexistente en la mesa."
		return false

	if meld.type != Meld.TYPE_STRAIGHT:
		result_message = "Solo es necesario mover comodines en seguidillas."
		return false

	var cards: Array[CardInstance] = meld.cards.duplicate()
	var joker_idx := _find_joker_index(cards)
	if joker_idx == -1:
		result_message = "Esta seguidilla no tiene un comodín desplazable."
		return false

	var joker := cards[joker_idx]
	cards.remove_at(joker_idx)
	if move_to_start:
		cards.push_front(joker)
	else:
		cards.push_back(joker)

	var validation: Dictionary = MeldValidator.validate_straight(cards)
	if validation.is_empty():
		result_message = "El movimiento dejaría dos comodines seguidos o fuera de rango (As..As)."
		return false

	result_data["joker_id"] = joker.instance_id
	result_data["ordered_cards"] = cards
	result_data["new_ace_mode"] = validation.get("ace_mode", meld.ace_mode)
	return true


# --- Ejecución ---

func execute(state: MatchState) -> bool:
	generated_events.clear()
	if not can_execute(state):
		return false

	var round_state := state.current_round
	var meld := round_state.meld_by_id(meld_id)

	var ordered_cards: Array = result_data["ordered_cards"]
	var new_ace_mode: StringName = result_data["new_ace_mode"]

	meld.replace_cards(ordered_cards, new_ace_mode)

	var meld_view := meld.to_view()
	var side_label := "inicio" if move_to_start else "final"

	executed = true
	result_data["meld_view"] = meld_view
	result_message = "Comodín reubicado al %s de la seguidilla." % side_label

	generated_events.append(Events.create(&"JOKER_MOVED", {
		"player_id": player_id,
		"meld_id": meld_id,
		"joker_id": result_data["joker_id"],
		"move_to_start": move_to_start,
		"meld": meld_view,
	}))
	return true


# --- Helpers internos ---

func _find_joker_index(cards: Array[CardInstance]) -> int:
	if joker_card_id != &"":
		for i in range(cards.size()):
			if cards[i].instance_id == joker_card_id and cards[i].is_wildcard():
				return i
		return -1

	for i in range(cards.size()):
		if cards[i].is_wildcard():
			return i
	return -1