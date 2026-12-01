class_name RoundRequirements
extends RefCounted
## core/rules/round_requirements.gd
## RESUMEN: Verifica si las jugadas que un jugador quiere bajar cumplen el patrón de
## la ronda (rondas 1 a 4, que se repiten en ciclo) o el de Rommy 500 / duelo final
## de 2 jugadores. El patrón y los límites de cartas salen de RulesConfig.rounds.

var config: RulesConfig = null
var validator: MeldValidator = null


func _init(p_config: RulesConfig = null, p_validator: MeldValidator = null) -> void:
	config = p_config if p_config != null else RulesConfig.new()
	validator = p_validator if p_validator != null else MeldValidator.new(config)


## Jugadas exigidas en la ronda, ej. [TRIO, RUN].
func required_for(round_number: int, is_final_duel: bool = false) -> Array[StringName]:
	return config.requirement_for_round(round_number, is_final_duel)


## True si en esa ronda todo se baja de una vez (Rommy 500 / duelo final).
func is_all_at_once(round_number: int, is_final_duel: bool = false) -> bool:
	return config.is_all_at_once(round_number, is_final_duel)


## Texto corto del patrón para mostrar al jugador: "trío + seguidilla".
func describe(round_number: int, is_final_duel: bool = false) -> String:
	var names: Array[String] = []
	for kind in required_for(round_number, is_final_duel):
		names.append("trío" if kind == RulesConfig.KIND_TRIO else "seguidilla")
	return " + ".join(names)


## Valida la primera bajada: `melds_cards` es una lista de grupos de cartas
## ([[c1, c2, c3], [c4, c5, c6, c7]]). Cada grupo debe ser una jugada válida y entre
## todos deben cumplir el patrón de la ronda.
func check_initial_meld(round_number: int, melds_cards: Array, is_final_duel: bool = false) -> ValidationResult:
	var rule := config.round_rule(round_number, is_final_duel)
	var pattern: Array = rule["pattern"]
	var exact: bool = rule["exact"]
	var min_cards: int = rule["min_cards"]
	var max_cards: int = rule["max_cards"]

	var counts := {RulesConfig.KIND_TRIO: 0, RulesConfig.KIND_RUN: 0}
	var trio_values: Dictionary = {}
	var total_cards := 0

	for group in melds_cards:
		if not (group is Array):
			return ValidationResult.fail(ValidationResult.NOT_A_MELD, "Formato de jugada inválido.")
		var typed_group: Array[CardInstance] = []
		typed_group.assign(group)
		total_cards += typed_group.size()

		var result := validator.validate(typed_group)
		if not result.ok:
			return result
		if not pattern.has(result.kind):
			return ValidationResult.fail(
				ValidationResult.REQUIREMENT_NOT_MET,
				"Esta ronda solo admite %s." % describe(round_number, is_final_duel)
			)
		if result.kind == RulesConfig.KIND_TRIO:
			var rank := validator.trio_rank(typed_group)
			if trio_values.has(rank):
				return ValidationResult.fail(
					ValidationResult.DUPLICATE_TRIO_VALUE,
					"Los tríos de la ronda deben tener valores distintos (repetiste %s)." % String(rank)
				)
			trio_values[rank] = true
		counts[result.kind] += 1

	var needed_trios := pattern.count(RulesConfig.KIND_TRIO)
	var needed_runs := pattern.count(RulesConfig.KIND_RUN)
	var enough = counts[RulesConfig.KIND_TRIO] >= needed_trios and counts[RulesConfig.KIND_RUN] >= needed_runs
	if exact:
		enough = counts[RulesConfig.KIND_TRIO] == needed_trios and counts[RulesConfig.KIND_RUN] == needed_runs
	if not enough:
		return ValidationResult.fail(
			ValidationResult.REQUIREMENT_NOT_MET,
			"La ronda %d requiere %s." % [config.effective_round(round_number, is_final_duel), describe(round_number, is_final_duel)]
		)

	if total_cards < min_cards or (max_cards > 0 and total_cards > max_cards):
		return ValidationResult.fail(
			ValidationResult.REQUIREMENT_NOT_MET,
			"La ronda %d requiere bajar %s." % [config.effective_round(round_number, is_final_duel), _cards_range_text(min_cards, max_cards)]
		)

	return ValidationResult.success()


# Texto del rango de cartas: "exactamente 10 cartas", "entre 8 y 14 cartas", "al menos 7 cartas"
func _cards_range_text(min_cards: int, max_cards: int) -> String:
	if max_cards > 0 and min_cards == max_cards:
		return "exactamente %d cartas" % min_cards
	if max_cards > 0:
		return "entre %d y %d cartas" % [min_cards, max_cards]
	return "al menos %d cartas" % min_cards
