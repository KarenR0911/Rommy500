class_name Scoring
extends RefCounted
## core/rules/scoring.gd
## RESUMEN: Calcula los puntos de las cartas que quedan en la mano al cerrar la ronda,
## los suma al puntaje de cada jugador, marca como eliminados a quienes llegan a 500
## y evalúa el estado de la partida (ganador, duelo final, fin de partida).
## Los puntos de cada carta salen de su CardDefinition, que ya los tomó de RulesConfig.

var config: RulesConfig = null


func _init(p_config: RulesConfig = null) -> void:
	config = p_config if p_config != null else RulesConfig.new()


## Puntos de un tipo de carta (5, 10, 15 o 25).
func card_points(definition: CardDefinition) -> int:
	return definition.points if definition != null else 0


## Puntos de las cartas que le quedan en la mano al jugador.
func hand_points(player: PlayerState) -> int:
	return player.hand_points()


func is_eliminated(score: int) -> bool:
	return score >= config.elimination_points


## Cierra la ronda: quien se quedó sin cartas (winner_id) suma 0; los demás jugadores
## en competencia suman los puntos de su mano. Con winner_id = -1 (nadie cerró,
## ej. se agotó el mazo) todos suman su mano. Actualiza `round_score`, `score` y
## `eliminated` de cada jugador y devuelve una entrada por jugador:
## [{"player_id", "round_points", "score", "eliminated"}].
func apply_round_end(state: MatchState, winner_id: int) -> Array[Dictionary]:
	var results: Array[Dictionary] = []
	for player in state.players:
		if player.eliminated:
			continue
		var points := 0 if player.id == winner_id else hand_points(player)
		player.round_score = points
		player.score += points
		if is_eliminated(player.score):
			player.eliminated = true
		results.append({
			"player_id": player.id,
			"round_points": points,
			"score": player.score,
			"eliminated": player.eliminated,
		})
	return results


## Estado de la partida tras cerrar una ronda:
## "active_ids": jugadores que siguen en competencia; "eliminated_ids": eliminados;
## "is_final_duel": quedan exactamente 2; "match_finished": queda 1 o ninguno;
## "winner_id": ganador (-1 si la partida sigue). Si todos pasan de 500, gana quien
## tenga menos puntos. "cycle_completed": se terminó un ciclo de rondas y siguen más de 2.
func evaluate_match_status(state: MatchState) -> Dictionary:
	var active_ids: Array[int] = []
	var eliminated_ids: Array[int] = []
	for player in state.players:
		if player.eliminated:
			eliminated_ids.append(player.id)
		else:
			active_ids.append(player.id)

	var active_count := active_ids.size()
	var match_finished := active_count <= 1
	var winner_id := -1
	if active_count == 1:
		winner_id = active_ids[0]
	elif active_count == 0 and not state.players.is_empty():
		var best: PlayerState = state.players[0]
		for player in state.players:
			if player.score < best.score:
				best = player
		winner_id = best.id

	var completed_rounds := state.current_round.number if state.current_round != null else 0
	return {
		"active_ids": active_ids,
		"active_count": active_count,
		"eliminated_ids": eliminated_ids,
		"is_final_duel": state.players.size() > 2 and active_count == 2,
		"match_finished": match_finished,
		"winner_id": winner_id,
		"cycle_completed": active_count > 2 and completed_rounds > 0 and completed_rounds % config.cycle_rounds == 0,
	}
