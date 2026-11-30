class_name CommandPlayMelds
extends Command
##
## Valida y baja todas las combinaciones exigidas por la ronda actual de una sola vez
## durante la fase de acción (`PHASE_ACTION`).
##
## Al ejecutarse:
## - Verifica que sea el turno del jugador, esté en `PHASE_ACTION`, no haya bajado
##   aún en esta ronda (`PlayerState.is_down == false`) y posea las cartas elegidas.
## - Valida el conjunto contra `RoundState.requirement` (soportando As alto/bajo y
##   variantes de posición del comodín con `variant_index`).
## - Extrae las cartas de `PlayerState.hand`, cambia su zona a `CardInstance.ZONE_TABLE`,
##   crea las instancias `Meld` con `RoundState.next_meld_id()` y las añade a `RoundState.table`.
## - Marca `PlayerState.is_down = true` y emite `Events.MELDS_PLAYED`.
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
	if player == null or player.is_down:
		result_message = "Ya bajaste tu jugada completa en esta ronda."
		return false

	if selected_card_ids.is_empty():
		result_message = "Selecciona las cartas de tu jugada completa para bajarte."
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

	var options: Array[Dictionary] = MeldValidator.get_full_meld_options(
		selected_cards,
		round_state.requirement
	)
	if options.is_empty():
		result_message = "Bajada inválida o incompleta: revisa los requisitos de la ronda y reglas de comodines."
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

	# Extrae las cartas de la mano usando remove_card() y las pasa a zona de mesa
	for card_id in selected_card_ids:
		var removed := player.remove_card(card_id)
		if removed != null:
			removed.move_to(CardInstance.ZONE_TABLE, player_id)

	# Construye cada Meld puro y lo registra en la mesa única de RoundState
	var created_melds: Array[Meld] = []
	var melds_view: Array[Dictionary] = []

	for meld_spec in raw_melds:
		var meld_type: StringName = meld_spec.get("type", Meld.TYPE_TRIO)
		var ace_mode: StringName = meld_spec.get("ace_mode", Meld.ACE_NONE)
		var ordered_cards: Array[CardInstance] = []
		ordered_cards.assign(meld_spec.get("cards", []))

		var new_meld := Meld.new(
			round_state.next_meld_id(),
			player_id,
			meld_type,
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
	result_message = "%s bajó la jugada completa de la ronda." % player.name

	generated_events.append(Events.create(Events.MELDS_PLAYED, {
		"player_id": player_id,
		"melds": melds_view,
		"hand_size": player.hand.size(),
	}))
	return true


# --- Helpers internos ---

func _find_in_hand(player: PlayerState, instance_id: StringName) -> CardInstance:
	for card in player.hand:
		if card.instance_id == instance_id:
			return card
	return null