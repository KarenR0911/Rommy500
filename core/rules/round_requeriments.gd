class_name RoundRequirements
## RESUMEN: Verifica si las combinaciones que un jugador baja cumplen con el objetivo de la 
## ronda actual (Rondas 1 a 4) o con la modalidad "Rommy 500" / fase final de dos jugadores.
extends RefCounted

## NOTA DE DEPENDENCIAS FUTURAS (AÚN NO EXISTEN EN EL PROYECTO):
## - Desde [core/match/round_state.gd] y [commands/meld_cards.gd]: se llamará
##   `validate_melds_for_round(round_number, melds_cards_list, is_final_duel)` para saber si
##   las jugadas que un jugador intenta bajar cumplen con la ronda actual o con el duelo final.

## `melds_cards_list` es un Array de Arrays de cartas: [ [c1, c2, c3], [c4, c5, c6, c7] ].
## `is_final_duel`: true cuando solo quedan 2 jugadores con < 500 puntos (todo se juega como Rommy 500).
static func validate_melds_for_round(round_number: int, melds_cards_list: Array, is_final_duel: bool = false) -> Dictionary:
	var effective_round := 4 if is_final_duel else (((round_number - 1) % 4) + 1)

	var trios: Array = []
	var sequences: Array = []
	var total_cards := 0

	for group in melds_cards_list:
		if not (group is Array):
			return {"valid": false, "reason": "Formato de jugada inválido."}
		total_cards += group.size()
		var res := MeldValidator.validate_meld(group)
		if not res.get("valid", false):
			return {"valid": false, "reason": res.get("reason", "Jugada inválida.")}
		if res.get("type") == "TRIO":
			trios.append(group)
		elif res.get("type") == "SEQUENCE":
			sequences.append(group)

	match effective_round:
		1:
			# Ronda 1: 1 trío y 1 seguidilla (mínimo 7 cartas: 3 + 4)
			if trios.size() < 1 or sequences.size() < 1 or total_cards < 7:
				return {
					"valid": false,
					"reason": "Ronda 1 requiere al menos 1 trío y 1 seguidilla (mínimo 7 cartas)."
				}
		2:
			# Ronda 2: 2 seguidillas (mínimo 8 cartas y máximo 14)
			if sequences.size() < 2 or trios.size() > 0:
				return {
					"valid": false,
					"reason": "Ronda 2 requiere exactamente 2 seguidillas."
				}
			if total_cards < 8 or total_cards > 14:
				return {
					"valid": false,
					"reason": "Ronda 2 requiere entre 8 y 14 cartas en total."
				}
		3:
			# Ronda 3: 3 tríos (mínimo 9 cartas)
			if trios.size() < 3 or sequences.size() > 0 or total_cards < 9:
				return {
					"valid": false,
					"reason": "Ronda 3 requiere al menos 3 tríos (mínimo 9 cartas)."
				}
		4:
			# Ronda 4 ("Rommy 500") o fase final de 2 jugadores: 2 tríos y 1 seguidilla (10 cartas)
			if trios.size() != 2 or sequences.size() != 1 or total_cards != 10:
				return {
					"valid": false,
					"reason": "Rommy 500 requiere 2 tríos y 1 seguidilla sumando exactamente 10 cartas."
				}

	return {"valid": true, "effective_round": effective_round, "total_cards": total_cards}

static func is_all_at_once_round(round_number: int, is_final_duel: bool = false) -> bool:
	if is_final_duel:
		return true
	return (((round_number - 1) % 4) + 1) == 4
