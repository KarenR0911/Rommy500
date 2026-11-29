class_name RulesEngine
## RESUMEN: Coordina las validaciones de reglas para las acciones del turno (descartar, 
## comprar fuera de turno, bajarse, pegar cartas y ganar la ronda).

extends RefCounted

## NOTA DE DEPENDENCIAS FUTURAS (AÚN NO EXISTEN EN EL PROYECTO):
## - Desde [commands/*.gd] (`draw_from_deck.gd`, `take_discard.gd`, `meld_cards.gd`,
##   `extend_meld.gd`, `discard_card.gd`, `pass_turn.gd`): llamarán los métodos de validación
##   de este motor antes o durante la ejecución de cada comando.
## - Desde [core/match/round_state.gd] / [core/match/match_state.gd]: consultará el estado
##   de turno, si ya levantó carta del descarte para impedir descartarla en el mismo turno,
##   y si la ronda es "Rommy 500" (sin bajarse por partes ni descarte final).

## Valida si un jugador puede descartar `card` en su turno actual.
## En Rommy 500 no se puede descartar en el mismo turno la carta exacta que se acaba de levantar del descarte.
static func can_discard_card(card: Variant, card_taken_from_discard_this_turn: Variant, is_final_or_round4: bool = false, remaining_hand_after_discard: int = 1) -> Dictionary:
	if card == null:
		return {"valid": false, "reason": "No se ha seleccionado ninguna carta para descartar."}

	if is_final_or_round4 and remaining_hand_after_discard > 0:
		return {
			"valid": false,
			"reason": "En Rommy 500 no se permite descarte final si no se cierra la mano de golpe."
		}

	if card_taken_from_discard_this_turn != null and card == card_taken_from_discard_this_turn:
		return {
			"valid": false,
			"reason": "No puedes descartar en este mismo turno la carta que acabas de tomar del descarte."
		}

	return {"valid": true}

## Valida una compra fuera de turno (pedir descarte a quienes juegan antes y robar 1 carta de castigo del mazo).
static func can_buy_discard(is_player_turn: bool, permission_granted_by_prior_players: bool, deck_has_cards: bool) -> Dictionary:
	if is_player_turn:
		return {"valid": false, "reason": "En tu propio turno tomas normalmente, no necesitas comprar fuera de turno."}
	if not permission_granted_by_prior_players:
		return {"valid": false, "reason": "Debes obtener permiso de quienes juegan antes que tú para comprar ese descarte."}
	if not deck_has_cards:
		return {"valid": false, "reason": "No hay cartas suficientes en el mazo para tomar la carta de castigo."}
	return {"valid": true, "penalty_draws": 1, "total_cards_gained": 2}

## Valida si un jugador puede bajarse con un conjunto de jugadas.
## En Ronda 4 ("Rommy 500") o fase final de 2 jugadores, debe bajarse todo de una vez (sin bajarse por partes).
static func can_meld_initial(round_number: int, melds_cards_list: Array, is_final_duel: bool = false, already_melded_this_round: bool = false) -> Dictionary:
	var is_r4 := RoundRequirements.is_all_at_once_round(round_number, is_final_duel)
	if is_r4 and already_melded_this_round:
		return {"valid": false, "reason": "En Rommy 500 no se permite bajarse por partes."}

	var req_res := RoundRequirements.validate_melds_for_round(round_number, melds_cards_list, is_final_duel)
	if not req_res.get("valid", false):
		return req_res

	return {"valid": true, "must_close_all_at_once": is_r4}

## Valida si un jugador puede pegar cartas a un grupo ya bajado en la mesa.
static func can_extend_existing_meld(existing_cards: Array, extra_cards: Array, append_to_end: bool = true) -> Dictionary:
	return MeldValidator.can_extend_meld(existing_cards, extra_cards, append_to_end)

## Verifica si el jugador ganó la ronda al quedarse sin cartas.
static func check_round_win(hand_cards: Array) -> bool:
	return hand_cards.is_empty()
