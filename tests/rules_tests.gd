extends SceneTree
## tests/rules_tests.gd
## Runner mínimo sin dependencias externas:
##   godot --headless -s tests/rules_tests.gd
## Cubre tamaños exactos, jokers, As, mazos, tríos distintos y compra del descarte.

var _failures: int = 0
var _config: RulesConfig
var _catalog: CardCatalog
var _validator: MeldValidator
var _requirements: RoundRequirements
var _serial: int = 0


func _initialize() -> void:
	_config = RulesConfig.new()
	_catalog = CardCatalog.build(_config)
	_validator = MeldValidator.new(_config)
	_requirements = RoundRequirements.new(_config, _validator)

	_test_deck_counts()
	_test_trio_sizes()
	_test_run_sizes()
	_test_jokers()
	_test_aces()
	_test_round_three_distinct_values()
	_test_purchase()

	if _failures == 0:
		print("OK: todas las pruebas de reglas pasaron.")
		quit(0)
	else:
		push_error("FALLARON %d pruebas de reglas." % _failures)
		quit(1)


func _test_deck_counts() -> void:
	_expect(_config.deck_count_for(2) == 2, "2 jugadores usan 2 mazos")
	_expect(_config.deck_count_for(3) == 2, "3 jugadores usan 2 mazos")
	_expect(_config.deck_count_for(4) == 3, "4 jugadores usan 3 mazos")
	_expect(_config.deck_count_for(6) == 3, "6 jugadores usan 3 mazos")


func _test_trio_sizes() -> void:
	_expect(_validator.validate_trio(_cards(["C_7", "D_7", "P_7"])).ok, "trío exacto de 3 es válido")
	_expect(_validator.validate_trio(_cards(["C_7", "D_7", "P_7", "T_7"])).code == ValidationResult.WRONG_SIZE, "trío de 4 es inválido")
	_expect(_validator.validate_trio(_cards(["C_7", "JOKER", "D_7"])).ok, "trío 2 naturales + joker intercalado es válido")
	_expect(_validator.validate_trio(_cards(["C_7", "JOKER", "JOKER"])).code == ValidationResult.TOO_MANY_JOKERS, "trío con 2 jokers es inválido")


func _test_run_sizes() -> void:
	_expect(_validator.validate_run(_cards(["P_9", "P_10", "P_J", "P_Q"])).ok, "seguidilla exacta de 4 es válida")
	_expect(_validator.validate_run(_cards(["P_9", "P_10", "P_J"])).code == ValidationResult.WRONG_SIZE, "seguidilla de 3 es inválida")
	_expect(_validator.validate_run(_cards(["P_9", "P_10", "P_J", "P_Q", "P_K"])).code == ValidationResult.WRONG_SIZE, "seguidilla de 5 es inválida")
	_expect(_validator.validate_run(_cards(["P_9", "P_10", "JOKER", "P_Q"])).ok, "seguidilla con joker intercalado es válida")


func _test_jokers() -> void:
	_expect(_validator.validate_run(_cards(["JOKER", "P_10", "P_J", "P_Q"])).code == ValidationResult.JOKER_NOT_INTERIOR, "joker en extremo es inválido")
	_expect(_validator.validate_run(_cards(["P_9", "JOKER", "JOKER", "P_Q"])).code == ValidationResult.TOO_MANY_JOKERS or _validator.validate_run(_cards(["P_9", "JOKER", "JOKER", "P_Q"])).code == ValidationResult.JOKER_NOT_INTERIOR, "dos jokers seguidos son inválidos")


func _test_aces() -> void:
	_expect(_validator.validate_run(_cards(["C_A", "C_2", "C_3", "C_4"])).ok, "As bajo es válido")
	_expect(_validator.validate_run(_cards(["C_J", "C_Q", "C_K", "C_A"])).ok, "As alto es válido")
	_expect(not _validator.validate_run(_cards(["C_Q", "C_K", "C_A", "C_2"])).ok, "Q-K-A-2 no da la vuelta")


func _test_round_three_distinct_values() -> void:
	var distinct_groups: Array = [
		_cards(["C_7", "D_7", "P_7"]),
		_cards(["C_8", "D_8", "P_8"]),
		_cards(["C_9", "D_9", "P_9"]),
	]
	_expect(_requirements.check_initial_meld(3, distinct_groups).ok, "R3 con tres tríos distintos es válida")

	var repeated_groups: Array = [
		_cards(["C_7", "D_7", "P_7"]),
		_cards(["C_7", "D_7", "T_7"]),
		_cards(["C_9", "D_9", "P_9"]),
	]
	var duplicate := _requirements.check_initial_meld(3, repeated_groups)
	_expect(not duplicate.ok and duplicate.code == ValidationResult.DUPLICATE_TRIO_VALUE, "R3 rechaza valores de trío repetidos")


func _test_purchase() -> void:
	var service := LocalMatchService.new(_config)
	var state := service.new_match(2, ["Uno", "Dos"], 12345)
	_expect(state != null, "se crea una partida local de 2 jugadores")
	if state == null:
		return

	var buyer_id := service.next_player_id()
	var before_hand := state.player_by_id(buyer_id).hand.size()
	var before_discard := String(state.current_round.deck.peek_discard().instance_id)
	var before_discard_count := state.current_round.deck.discard_count()
	var events := service.buy_discard(buyer_id)
	var bought := false
	for event in events:
		if StringName(str(event.get("type", ""))) == Events.CARD_PURCHASED:
			bought = true
	_expect(bought, "la compra del descarte se ejecuta")
	_expect(state.player_by_id(buyer_id).hand.size() == before_hand + 2, "la compra entrega descarte + castigo")
	_expect(state.current_round.deck.discard_count() == before_discard_count - 1, "la compra retira la carta visible del descarte")
	_expect(state.player_by_id(buyer_id).has_card(StringName(before_discard)), "la carta comprada entra en la mano del comprador")


func _cards(ids: Array) -> Array[CardInstance]:
	var result: Array[CardInstance] = []
	for raw_id in ids:
		_serial += 1
		var definition_id := StringName(str(raw_id))
		result.append(CardInstance.new(
			StringName("test_%d_%s" % [_serial, String(definition_id)]),
			_catalog.get_definition(definition_id)
		))
	return result


func _expect(condition: bool, label: String) -> void:
	if not condition:
		_failures += 1
		push_error("FALLO: " + label)
	else:
		print("OK: " + label)
