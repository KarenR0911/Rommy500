class_name Scoring
## RESUMEN: Calcula los puntos de las cartas restantes en mano al cerrar ronda y evalúa el 
## estado de la partida (eliminados por 500 puntos, repetición de ciclo o duelo final).

extends RefCounted

## NOTA DE DEPENDENCIAS FUTURAS (AÚN NO EXISTEN EN EL PROYECTO):
## - Desde [core/match/player_state.gd]: se leerá/actualizará el puntaje acumulado de cada jugador
##   (`score`, `hand`, `is_eliminated`).
## - Desde [core/match/match_state.gd] / [core/match/round_state.gd]: se llamará
##   `calculate_hand_points(hand)` al cerrar ronda y `evaluate_match_status(players_data)` para
##   detectar eliminados (>= 500 puntos), si se repite el ciclo de 4 rondas o si entra en fase final.

static func calculate_hand_points(cards_in_hand: Array) -> int:
	var total := 0
	for card in cards_in_hand:
		var rank := MeldValidator._get_rank(card)
		total += RulesConfig.get_rank_points(rank)
	return total

## `players_data` puede ser un Array de Dictionaries:
## [{"id": "p1", "score": 120, "hand_count": 3}, ...]
static func evaluate_match_status(players_data: Array, completed_rounds: int) -> Dictionary:
	var active_players: Array = []
	var eliminated_ids: Array = []

	for p in players_data:
		var score := int(p.get("score", 0))
		var pid = p.get("id", "")
		if score >= RulesConfig.ELIMINATION_POINTS:
			eliminated_ids.append(pid)
		else:
			active_players.append(p)

	var active_count := active_players.size()
	var is_final_duel := active_count == 2
	var match_finished := active_count <= 1

	var winner_id = null
	if active_count == 1:
		winner_id = active_players[0].get("id", null)
	elif active_count == 0 and players_data.size() > 0:
		# Caso borde si todos superaron 500: gana quien tenga menor puntaje
		var best = players_data[0]
		for p in players_data:
			if int(p.get("score", 999999)) < int(best.get("score", 999999)):
				best = p
		winner_id = best.get("id", null)

	# Si se completan las 4 rondas reglamentarias y quedan > 2 jugadores vivos, se repite el ciclo
	var should_repeat_cycle := (not is_final_duel) and (not match_finished) and (active_count > 2) and (completed_rounds % RulesConfig.TOTAL_REGULAR_ROUNDS == 0)

	return {
		"active_players": active_players,
		"active_count": active_count,
		"eliminated_ids": eliminated_ids,
		"is_final_duel": is_final_duel,
		"match_finished": match_finished,
		"winner_id": winner_id,
		"should_repeat_cycle": should_repeat_cycle
	}
