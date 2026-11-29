class_name RulesConfig
## RESUMEN: Define las constantes y tablas generales de las reglas del juego 
## (límite de 500 puntos, cartas iniciales, cantidad de mazos según jugadores, puntaje por 
## carta y ciclo de rondas).
extends RefCounted

## NOTA DE DEPENDENCIAS FUTURAS (AÚN NO EXISTEN EN EL PROYECTO):
## - Desde [core/deck/deck_factory.gd] / [core/match/match_state.gd]: se consultará
##   `get_deck_count_for_players(player_count)` para saber cuántos mazos con jokers crear
##   (3 para 3 jugadores; 4 para 4-6; 5 para 7-9; 6 para 10-11).
## - Desde [core/match/round_state.gd] / [core/match/match_state.gd]: se consultarán
##   `ELIMINATION_POINTS` (500), `INITIAL_HAND_SIZE` (10) y `get_card_points(card)`.

const ELIMINATION_POINTS: int = 500
const INITIAL_HAND_SIZE: int = 10
const TOTAL_REGULAR_ROUNDS: int = 4

const SEQUENCE_RANKS: Array[String] = [
	"A", "2", "3", "4", "5", "6", "7", "8", "9", "10", "J", "Q", "K", "A"
]

const CARD_POINTS: Dictionary = {
	"2": 5, "3": 5, "4": 5, "5": 5, "6": 5, "7": 5, "8": 5, "9": 5,
	"10": 10, "J": 10, "Q": 10, "K": 10,
	"A": 15,
	"JOKER": 25
}

static func get_deck_count_for_players(player_count: int) -> int:
	if player_count <= 3:
		return 3
	elif player_count <= 6:
		return 4
	elif player_count <= 9:
		return 5
	else:
		return 6

static func get_rank_points(rank: String) -> int:
	var key := rank.strip_edges().to_upper()
	if key == "MONO" or key == "COMODIN" or key == "COMODÍN":
		key = "JOKER"
	return int(CARD_POINTS.get(key, 0))
