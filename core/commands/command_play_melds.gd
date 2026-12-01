class_name CommandPlayMelds
extends Command
##
## Valida y baja las jugadas de la mano durante la fase de acción (`PHASE_ACTION`).
## La selección llega sin agrupar: el motor busca cómo repartir las cartas en jugadas
## válidas (con su orden, joker y As) y `variant_index` elige entre las opciones posibles.
##
## Al ejecutarse:
## - Verifica turno activo, `PHASE_ACTION`, posesión de las cartas y que haya al menos
##   una opción en `RulesEngine.meld_options` (primera bajada: cumple el patrón de la
##   ronda; ya bajado: jugadas sueltas, salvo en Rommy 500 / duelo final).
## - Quita las cartas de `PlayerState.hand`, las pasa a `CardInstance.ZONE_MELD` y crea
##   los `Meld` con `RoundState.next_meld_id()` en `RoundState.table`.
## - Marca `PlayerState.is_down = true` y reporta `Events.MELDS_PLAYED`.
## - Si la mano queda vacía, cierra el turno con `RulesEngine.close_turn` (gana la ronda).
##
## Trabaja sobre `MatchState`, `RoundState`, `PlayerState`, `CardInstance`, `Meld` y `MeldValidator`.

var selected_card_ids: Array[StringName] = []
var variant_index: int = 0


func _init(
	p_player_id: int = -1,
	p_selected_card_ids: Array[StringName] = [],
	p_variant_index: int = 0
) -> void:
	super._init(p_player_id)
	selected_card_ids = p_selected_card_ids.duplicate()
	variant_index = p_variant_index


# --- Validación ---

func can_execute(state: MatchState) -> bool:
	if state == null or state.current_round == null or state.status != MatchState.STATUS_PLAYING:
		result_message = "No hay una ronda activa en la partida."
		return false

	if not state.can_act(player_id):
		result_message = "No es tu turno o no puedes actuar en este momento."
		return false

	var round_state := state.current_round
	if round_state.phase != RoundState.PHASE_ACTION:
		result_message = "Debes robar una carta en tu turno antes de bajarte."
		return false

	var player := state.player_by_id(player_id)
	if player == null:
		result_message = "El jugador no existe en la partida."
		return false
	if player.is_down and rules().is_all_at_once(state):
		result_message = "En Rommy 500 no se permite bajarse por partes."
		return false

	if selected_card_ids.is_empty():
		result_message = "Selecciona las cartas de tus jugadas para bajarte."
		return false

	# Resuelve los instance_id a CardInstance reales desde la mano (evita duplicados o cartas ajenas)
	var selected_cards: Array[CardInstance] = []
	var seen_ids: Dictionary = {}
	for card_id in selected_card_ids:
		if seen_ids.has(card_id):
			result_message = "Hay cartas duplicadas en la selección."
			return false
		var card := _find_in_hand(player, card_id)
		if card == null:
			result_message = "Una o más cartas seleccionadas no están en tu mano."
			return false
		seen_ids[card_id] = true
		selected_cards.append(card)

	var options: Array[Dictionary] = rules().meld_options(state, player_id, selected_cards)
	if options.is_empty():
		if player.is_down:
			result_message = "Las cartas seleccionadas no forman jugadas válidas."
		else:
			var pattern_text := rules().requirements.describe(round_state.number, rules().is_final_duel(state))
			result_message = "Bajada inválida: usa todas las cartas seleccionadas en jugadas válidas que cumplan %s." % pattern_text
		return false

	var safe_idx := clampi(variant_index, 0, options.size() - 1)
	result_data["available_options"] = options
	result_data["chosen_option"] = options[safe_idx]
	return true


# --- Ejecución ---

func execute(state: MatchState) -> bool:
	generated_events.clear()
	if not can_execute(state):
		return false

	var round_state := state.current_round
	var player := state.player_by_id(player_id)
	var chosen_option: Dictionary = result_data["chosen_option"]
	var raw_melds: Array = chosen_option.get("melds", [])

	# Saca las cartas de la mano y las pasa a la zona de mesa
	for card_id in selected_card_ids:
		var removed := player.remove_card(card_id)
		if removed != null:
			removed.move_to(CardInstance.ZONE_MELD, player_id)

	# Construye cada Meld y lo registra en la mesa única de RoundState
	var created_melds: Array[Meld] = []
	var melds_view: Array[Dictionary] = []

	for meld_spec in raw_melds:
		var meld_kind: StringName = meld_spec["kind"]
		var ace_mode: StringName = meld_spec["ace_mode"]
		var ordered_cards: Array[CardInstance] = []
		ordered_cards.assign(meld_spec["cards"])

		var new_meld := Meld.new(
			round_state.next_meld_id(),
			player_id,
			meld_kind,
			ordered_cards,
			ace_mode
		)
		round_state.table.append(new_meld)
		created_melds.append(new_meld)
		melds_view.append(new_meld.to_view())

	player.is_down = true
	executed = true
	result_data["melds"] = created_melds
	result_data["melds_view"] = melds_view
	result_message = "%s bajó sus jugadas." % player.name

	generated_events.append(Events.create(Events.MELDS_PLAYED, {
		"player_id": player_id,
		"melds": melds_view,
		"hand_size": player.hand.size(),
	}))

	# Sin cartas en la mano no hay descarte: el jugador gana la ronda
	if player.hand.is_empty():
		generated_events.append_array(rules().close_turn(state, player_id))
	return true


# --- Helpers internos ---

func _find_in_hand(player: PlayerState, instance_id: StringName) -> CardInstance:
	return player.card_by_id(instance_id)
