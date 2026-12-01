class_name CommandMoveJoker
extends Command
##
## Reubica un comodín (`JOKER`) dentro de una seguidilla ya bajada en la mesa, pasándolo
## al inicio o al final, siempre que la secuencia resultante siga siendo válida.
##
## OJO: con el reglamento actual (`RulesConfig.joker_must_be_interior = true`) el joker
## nunca puede quedar en un extremo, así que este comando siempre se rechaza. Solo
## funciona si el equipo permite jokers en los extremos (`joker_must_be_interior = false`).
##
## Al ejecutarse:
## - Verifica turno activo, `PHASE_ACTION` y jugador ya bajado (`PlayerState.is_down`).
## - Localiza el `Meld`, exige que sea una seguidilla (`Meld.KIND_RUN`) con un joker
##   y mueve el joker según `move_to_start`.
## - Valida la secuencia con `MeldValidator.validate_run` y actualiza el `Meld` con
##   `Meld.replace_cards()`. Reporta `Events.JOKER_MOVED`.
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

	if meld.kind != Meld.KIND_RUN:
		result_message = "Solo es necesario mover comodines en seguidillas."
		return false

	var cards: Array[CardInstance] = []
	cards.assign(meld.cards)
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

	var validation := rules().validator.validate_run(cards)
	if not validation.ok:
		result_message = "No se puede mover el comodín: %s" % validation.message
		return false

	result_data["joker_id"] = joker.instance_id
	result_data["ordered_cards"] = cards
	result_data["new_ace_mode"] = validation.ace_mode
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

	generated_events.append(Events.create(Events.JOKER_MOVED, {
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
			if cards[i].instance_id == joker_card_id and cards[i].is_joker():
				return i
		return -1

	for i in range(cards.size()):
		if cards[i].is_joker():
			return i
	return -1
