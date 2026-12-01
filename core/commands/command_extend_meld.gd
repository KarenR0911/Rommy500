class_name CommandExtendMeld
extends Command
##
## Añade una o más cartas de la mano del jugador a una jugada ya bajada en la mesa
## (`RoundState.table`, propia o de otro jugador). `variant_index` elige entre las
## formas válidas de pegarlas (al final o al inicio de la jugada).
##
## Al ejecutarse:
## - Verifica turno activo, `PHASE_ACTION`, jugador ya bajado (`PlayerState.is_down`)
##   y que las cartas existan sin duplicados en su mano.
## - Localiza el `Meld` por `meld_id` y pide las variantes a
##   `MeldValidator.extension_variants`.
## - Quita las cartas de la mano, las pasa a `CardInstance.ZONE_MELD` con el `owner_id`
##   del `Meld`, actualiza el `Meld` con `Meld.replace_cards()` y reporta
##   `Events.MELD_UPDATED`.
## - Si la mano queda vacía, cierra el turno con `RulesEngine.close_turn` (gana la ronda).
##
## Un joker solo se puede pegar si queda entre cartas naturales (regla de jokers
## intercalados): no se puede añadir en un extremo de la jugada.
##
## Trabaja sobre `MatchState`, `RoundState`, `PlayerState`, `CardInstance`, `Meld` y `MeldValidator`.

var meld_id: StringName = &""
var extra_card_ids: Array[StringName] = []
var variant_index: int = 0


func _init(
	p_player_id: int = -1,
	p_meld_id: StringName = &"",
	p_extra_card_ids: Array[StringName] = [],
	p_variant_index: int = 0
) -> void:
	super._init(p_player_id)
	meld_id = p_meld_id
	extra_card_ids = p_extra_card_ids.duplicate()
	variant_index = p_variant_index


# --- Validación ---

func can_execute(state: MatchState) -> bool:
	if state == null or state.current_round == null or state.status != MatchState.STATUS_PLAYING:
		result_message = "No hay una ronda activa en la partida."
		return false

	if not state.can_act(player_id):
		result_message = "Solo puedes extender jugadas en tu turno después de robar."
		return false

	var round_state := state.current_round
	if round_state.phase != RoundState.PHASE_ACTION:
		result_message = "Solo puedes extender jugadas durante la fase de acción."
		return false

	var player := state.player_by_id(player_id)
	if player == null or not player.is_down:
		result_message = "Primero debes bajar tu jugada completa de la ronda."
		return false

	if extra_card_ids.is_empty():
		result_message = "Selecciona las cartas que deseas añadir."
		return false

	var extra_cards: Array[CardInstance] = []
	var seen_ids: Dictionary = {}
	for card_id in extra_card_ids:
		if seen_ids.has(card_id):
			result_message = "Hay cartas duplicadas en la selección."
			return false
		var card := player.card_by_id(card_id)
		if card == null:
			result_message = "Una o más cartas seleccionadas no están en tu mano."
			return false
		seen_ids[card_id] = true
		extra_cards.append(card)

	var meld := round_state.meld_by_id(meld_id)
	if meld == null:
		result_message = "La jugada seleccionada en mesa no existe."
		return false

	var variants: Array[Dictionary] = rules().validator.extension_variants(meld, extra_cards)
	if variants.is_empty():
		result_message = "Las cartas seleccionadas no encajan en ese %s." % _kind_label(meld)
		return false

	var safe_idx := clampi(variant_index, 0, variants.size() - 1)
	result_data["available_variants"] = variants
	result_data["chosen_variant"] = variants[safe_idx]
	return true


# --- Ejecución ---

func execute(state: MatchState) -> bool:
	generated_events.clear()
	if not can_execute(state):
		return false

	var round_state := state.current_round
	var player := state.player_by_id(player_id)
	var meld := round_state.meld_by_id(meld_id)
	var owner := state.player_by_id(meld.owner_id)

	var chosen_variant: Dictionary = result_data["chosen_variant"]
	var ordered_cards: Array = chosen_variant["cards"]
	var new_ace_mode: StringName = chosen_variant["ace_mode"]

	var added_views: Array[Dictionary] = []
	for card_id in extra_card_ids:
		var removed := player.remove_card(card_id)
		if removed != null:
			removed.move_to(CardInstance.ZONE_MELD, meld.owner_id)
			added_views.append(removed.to_view())

	meld.replace_cards(ordered_cards, new_ace_mode)

	var meld_view := meld.to_view()
	var owner_name := owner.name if owner != null else "otro jugador"

	executed = true
	result_data["added_cards"] = added_views
	result_data["meld_view"] = meld_view
	result_message = "%s extendió el %s de %s." % [player.name, _kind_label(meld), owner_name]

	generated_events.append(Events.create(Events.MELD_UPDATED, {
		"player_id": player_id,
		"meld_id": meld_id,
		"meld_owner_id": meld.owner_id,
		"added_cards": added_views,
		"meld": meld_view,
		"hand_size": player.hand.size(),
	}))

	# Sin cartas en la mano no hay descarte: el jugador gana la ronda
	if player.hand.is_empty():
		generated_events.append_array(rules().close_turn(state, player_id))
	return true


# --- Helpers internos ---

func _kind_label(meld: Meld) -> String:
	return "trío" if meld.kind == Meld.KIND_TRIO else "seguidilla"
