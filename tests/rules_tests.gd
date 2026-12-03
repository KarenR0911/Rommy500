extends SceneTree
## tests/rules_tests.gd
## Runner mínimo sin dependencias externas:
##   godot --headless -s tests/rules_tests.gd
## Cubre el reglamento del PDF: tamaños mínimos de tríos y seguidillas, jokers, As,
## cantidad de mazos, patrones de ronda, pegar cartas, Rommy 500 (se baja toda la mano),
## roles Mano/Porra, joker inicial en el descarte y compra del descarte.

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
	_test_round_requirements()
	_test_extend_melds()
	_test_rommy_500_closes_whole_hand()
	_test_roles()
	_test_initial_joker()
	_test_purchase()

	if _failures == 0:
		print("OK: todas las pruebas de reglas pasaron.")
		quit(0)
	else:
		push_error("FALLARON %d pruebas de reglas." % _failures)
		quit(1)


func _test_deck_counts() -> void:
	_expect(_config.deck_count_for(2) == 3, "2 jugadores (duelo final) usan 3 mazos")
	_expect(_config.deck_count_for(3) == 3, "3 jugadores usan 3 mazos")
	_expect(_config.deck_count_for(4) == 4, "4 jugadores usan 4 mazos")
	_expect(_config.deck_count_for(6) == 4, "6 jugadores usan 4 mazos")
	_expect(_config.deck_count_for(7) == 5, "7 jugadores usan 5 mazos")
	_expect(_config.deck_count_for(9) == 5, "9 jugadores usan 5 mazos")
	_expect(_config.deck_count_for(10) == 6, "10 jugadores usan 6 mazos")
	_expect(_config.deck_count_for(11) == 6, "11 jugadores usan 6 mazos")


func _test_trio_sizes() -> void:
	_expect(_validator.validate_trio(_cards(["C_7", "D_7", "P_7"])).ok, "trío de 3 es válido")
	_expect(_validator.validate_trio(_cards(["C_7", "D_7", "P_7", "T_7"])).ok, "trío de 4 es válido (el mínimo es 3)")
	_expect(_validator.validate_trio(_cards(["C_7", "D_7", "P_7", "T_7", "C_7"])).ok, "trío de 5 es válido")
	_expect(_validator.validate_trio(_cards(["C_7", "D_7"])).code == ValidationResult.WRONG_SIZE, "trío de 2 es inválido")
	_expect(_validator.validate_trio(_cards(["C_7", "D_8", "P_7"])).code == ValidationResult.MIXED_RANK, "trío con valores distintos es inválido")
	_expect(_validator.validate_trio(_cards(["C_7", "JOKER", "D_7"])).ok, "trío 2 naturales + joker intercalado es válido")
	_expect(_validator.validate_trio(_cards(["C_7", "JOKER", "D_7", "P_7"])).ok, "trío de 4 con un joker intercalado es válido")
	_expect(_validator.validate_trio(_cards(["C_7", "JOKER", "JOKER"])).code == ValidationResult.TOO_MANY_JOKERS, "trío con 2 jokers es inválido")
	_expect(_validator.validate_trio(_cards(["C_7", "JOKER", "JOKER", "D_7"])).code == ValidationResult.TOO_MANY_JOKERS, "trío de 4 con 2 jokers es inválido")
	_expect(_validator.validate_trio(_cards(["JOKER", "JOKER", "JOKER"])).code == ValidationResult.TOO_MANY_JOKERS, "trío de puros jokers es inválido")
	_expect(_validator.validate_trio(_cards(["JOKER", "C_7", "D_7"])).code == ValidationResult.JOKER_NOT_INTERIOR, "joker en el extremo del trío es inválido")


func _test_run_sizes() -> void:
	_expect(_validator.validate_run(_cards(["P_9", "P_10", "P_J", "P_Q"])).ok, "seguidilla de 4 es válida")
	_expect(_validator.validate_run(_cards(["P_9", "P_10", "P_J"])).code == ValidationResult.WRONG_SIZE, "seguidilla de 3 es inválida")
	_expect(_validator.validate_run(_cards(["P_9", "P_10", "P_J", "P_Q", "P_K"])).ok, "seguidilla de 5 es válida (el mínimo es 4)")
	_expect(_validator.validate_run(_cards(["P_9", "P_10", "P_J", "P_Q", "P_K", "P_A"])).ok, "seguidilla de 6 terminando en As es válida")
	_expect(_validator.validate_run(_cards(["P_9", "P_10", "JOKER", "P_Q"])).ok, "seguidilla con joker intercalado es válida")
	_expect(_validator.validate_run(_cards(["P_9", "JOKER", "P_J", "P_Q", "P_K"])).ok, "seguidilla de 5 con joker intercalado es válida")
	_expect(_validator.validate_run(_cards(["P_4", "JOKER", "P_6", "JOKER", "P_8"])).ok, "seguidilla con dos jokers intercalados es válida")
	_expect(_validator.validate_run(_cards(["P_9", "P_10", "T_J", "P_Q"])).code == ValidationResult.MIXED_SUIT, "seguidilla con palo mixto es inválida")
	var too_long := _cards(["P_A", "P_2", "P_3", "P_4", "P_5", "P_6", "P_7", "P_8", "P_9", "P_10", "P_J", "P_Q", "P_K", "P_A", "P_2"])
	_expect(_validator.validate_run(too_long).code == ValidationResult.WRONG_SIZE, "seguidilla de más de 14 cartas es inválida")


func _test_jokers() -> void:
	_expect(_validator.validate_run(_cards(["JOKER", "P_10", "P_J", "P_Q"])).code == ValidationResult.JOKER_NOT_INTERIOR, "joker en extremo es inválido")
	_expect(_validator.validate_run(_cards(["P_9", "JOKER", "JOKER", "P_Q"])).code == ValidationResult.TOO_MANY_JOKERS or _validator.validate_run(_cards(["P_9", "JOKER", "JOKER", "P_Q"])).code == ValidationResult.JOKER_NOT_INTERIOR, "dos jokers seguidos son inválidos")
	_expect(not _validator.validate_run(_cards(["P_J", "P_Q", "P_K", "P_A", "JOKER"])).ok, "joker después del As es inválido")
	_expect(not _validator.validate_run(_cards(["JOKER", "P_A", "P_2", "P_3"])).ok, "joker antes del As es inválido")


func _test_aces() -> void:
	_expect(_validator.validate_run(_cards(["C_A", "C_2", "C_3", "C_4"])).ok, "As bajo es válido")
	_expect(_validator.validate_run(_cards(["C_J", "C_Q", "C_K", "C_A"])).ok, "As alto es válido")
	_expect(not _validator.validate_run(_cards(["C_Q", "C_K", "C_A", "C_2"])).ok, "Q-K-A-2 no da la vuelta")


func _test_round_requirements() -> void:
	# Ronda 1: un trío y una seguidilla, mínimo 7 cartas (sin tope).
	var r1_ok: Array = [_cards(["C_7", "D_7", "P_7"]), _cards(["P_9", "P_10", "P_J", "P_Q"])]
	_expect(_requirements.check_initial_meld(1, r1_ok).ok, "R1: trío de 3 + seguidilla de 4 (7 cartas) es válida")
	var r1_long: Array = [_cards(["C_7", "D_7", "P_7", "T_7"]), _cards(["P_9", "P_10", "P_J", "P_Q", "P_K"])]
	_expect(_requirements.check_initial_meld(1, r1_long).ok, "R1: trío de 4 + seguidilla de 5 (9 cartas) es válida")
	var r1_two_trios: Array = [_cards(["C_7", "D_7", "P_7"]), _cards(["C_9", "D_9", "P_9"])]
	_expect(_requirements.check_initial_meld(1, r1_two_trios).code == ValidationResult.REQUIREMENT_NOT_MET, "R1: dos tríos no cumplen el patrón")

	# Ronda 2: dos seguidillas, entre 8 y 14 cartas.
	var r2_ok: Array = [_cards(["P_9", "P_10", "P_J", "P_Q", "P_K"]), _cards(["C_2", "C_3", "C_4", "C_5"])]
	_expect(_requirements.check_initial_meld(2, r2_ok).ok, "R2: seguidillas de 5 y 4 (9 cartas) son válidas")
	var r2_max: Array = [
		_cards(["P_A", "P_2", "P_3", "P_4", "P_5", "P_6", "P_7"]),
		_cards(["C_2", "C_3", "C_4", "C_5", "C_6", "C_7", "C_8"]),
	]
	_expect(_requirements.check_initial_meld(2, r2_max).ok, "R2: 14 cartas es el máximo permitido")
	var r2_over: Array = [
		_cards(["P_A", "P_2", "P_3", "P_4", "P_5", "P_6", "P_7", "P_8"]),
		_cards(["C_2", "C_3", "C_4", "C_5", "C_6", "C_7", "C_8"]),
	]
	_expect(_requirements.check_initial_meld(2, r2_over).code == ValidationResult.REQUIREMENT_NOT_MET, "R2: 15 cartas supera el máximo de 14")

	# Ronda 3: tres tríos (mínimo 9 cartas). El reglamento NO exige valores distintos.
	var r3_distinct: Array = [_cards(["C_7", "D_7", "P_7"]), _cards(["C_8", "D_8", "P_8"]), _cards(["C_9", "D_9", "P_9"])]
	_expect(_requirements.check_initial_meld(3, r3_distinct).ok, "R3: tres tríos distintos son válidos")
	var r3_repeated: Array = [_cards(["C_7", "D_7", "P_7"]), _cards(["C_7", "D_7", "T_7"]), _cards(["C_9", "D_9", "P_9"])]
	_expect(_requirements.check_initial_meld(3, r3_repeated).ok, "R3: se permiten tríos del mismo valor")
	var r3_long: Array = [_cards(["C_7", "D_7", "P_7", "T_7"]), _cards(["C_8", "D_8", "P_8"]), _cards(["C_9", "D_9", "P_9"])]
	_expect(_requirements.check_initial_meld(3, r3_long).ok, "R3: un trío de 4 cartas es válido (10 cartas)")

	# Ronda 4 (Rommy 500): dos tríos y una seguidilla, mínimo 10 cartas.
	var r4_ok: Array = [_cards(["C_7", "D_7", "P_7"]), _cards(["C_9", "D_9", "P_9"]), _cards(["T_3", "T_4", "T_5", "T_6"])]
	_expect(_requirements.check_initial_meld(4, r4_ok).ok, "R4: dos tríos + seguidilla (10 cartas) es válida")
	var r4_short: Array = [_cards(["C_7", "D_7", "P_7"]), _cards(["C_9", "D_9", "P_9"]), _cards(["T_3", "T_4", "T_5"])]
	_expect(not _requirements.check_initial_meld(4, r4_short).ok, "R4: con 9 cartas no se puede cerrar")


func _test_extend_melds() -> void:
	var trio := Meld.new(&"m1", 1, Meld.KIND_TRIO, _cards(["C_7", "D_7", "P_7"]), Meld.ACE_NONE)
	_expect(_validator.can_extend(trio, _cards(["T_7"])).ok, "se puede pegar un 7 a un trío de 7")
	_expect(not _validator.can_extend(trio, _cards(["T_8"])).ok, "no se puede pegar un 8 a un trío de 7")
	_expect(not _validator.extension_variants(trio, _cards(["T_7"])).is_empty(), "hay una forma de pegar el 7 al trío")

	var run := Meld.new(&"m2", 1, Meld.KIND_RUN, _cards(["P_9", "P_10", "P_J", "P_Q"]), Meld.ACE_NONE)
	_expect(_validator.can_extend(run, _cards(["P_K"])).ok, "se puede alargar una seguidilla por el final")
	_expect(_validator.can_extend(run, _cards(["P_8"]), false).ok, "se puede alargar una seguidilla por el inicio")
	_expect(not _validator.can_extend(run, _cards(["T_K"])).ok, "no se pega una carta de otro palo a la seguidilla")

	var high := Meld.new(&"m3", 1, Meld.KIND_RUN, _cards(["P_10", "P_J", "P_Q", "P_K"]), Meld.ACE_NONE)
	_expect(_validator.can_extend(high, _cards(["P_A"])).ok, "se puede cerrar una seguidilla con el As alto")
	var with_ace := Meld.new(&"m4", 1, Meld.KIND_RUN, _cards(["P_10", "P_J", "P_Q", "P_K", "P_A"]), Meld.ACE_HIGH)
	_expect(not _validator.can_extend(with_ace, _cards(["P_2"])).ok, "no se pega el 2 después del As (K-A-2 no enlaza)")


func _test_rommy_500_closes_whole_hand() -> void:
	var service := LocalMatchService.new(_config)
	var state := service.new_match(2, ["Uno", "Dos"], 777)
	_expect(state != null, "se crea una partida de 2 jugadores para probar Rommy 500")
	if state == null:
		return
	var engine := service.engine
	_expect(state.current_round.number == 1, "una partida de 2 jugadores empieza en la ronda 1")
	_expect(
		engine.requirements.describe(state.current_round.number, engine.is_final_duel(state)) == "trío + seguidilla",
		"R1 en partida de 2 jugadores exige trío + seguidilla"
	)
	state.current_round.number = 4
	_expect(not engine.is_final_duel(state), "una partida creada con 2 jugadores no empieza como duelo final")
	_expect(engine.is_all_at_once(state), "en la ronda 4 se juega como Rommy 500")

	var player := state.player_by_id(service.current_player_id())
	player.hand.clear()
	var hand := _cards(["C_7", "D_7", "P_7", "C_9", "D_9", "P_9", "T_3", "T_4", "T_5", "T_6", "T_7"])
	for card in hand:
		player.add_card(card)

	var trio_a: Array = [hand[0], hand[1], hand[2]]
	var trio_b: Array = [hand[3], hand[4], hand[5]]
	var run_short: Array = [hand[6], hand[7], hand[8], hand[9]]
	var run_full: Array = [hand[6], hand[7], hand[8], hand[9], hand[10]]

	var partial := engine.can_meld(state, player.id, [trio_a, trio_b, run_short])
	_expect(not partial.ok and partial.code == ValidationResult.MUST_CLOSE_HAND, "Rommy 500: no se puede bajar solo una parte de la mano")
	var full := engine.can_meld(state, player.id, [trio_a, trio_b, run_full])
	_expect(full.ok, "Rommy 500: bajar toda la mano (11 cartas) cumple el patrón")
	_expect(engine.can_discard_card(state, player.id, hand[10].instance_id).ok, "Rommy 500: en un turno normal se puede descartar")

	state.current_round.phase = RoundState.PHASE_ACTION
	var ids: Array[StringName] = []
	for card in hand:
		ids.append(card.instance_id)
	var events := service.play_melds(player.id, ids)
	var round_closed := false
	for event in events:
		if StringName(str(event.get("type", ""))) == Events.ROUND_ENDED:
			round_closed = true
	_expect(player.hand.is_empty() and round_closed, "Rommy 500: bajar toda la mano cierra la ronda sin descarte final")


func _test_roles() -> void:
	var names: Array = ["A", "B", "C", "D"]
	var service := LocalMatchService.new(_config)
	var state := service.new_match(4, names, 4242)
	_expect(state != null, "se crea una partida de 4 jugadores para probar los roles")
	if state == null:
		return
	var order: Array[int] = state.current_round.turn_order
	_expect(state.mano_id != -1 and state.porra_id != -1, "el sorteo define Mano y Porra")
	_expect(state.mano_id != state.porra_id, "Mano y Porra son jugadores distintos")
	_expect(state.role_draw.size() == 4, "cada jugador sacó una carta en el sorteo")
	_expect(order[0] == state.mano_id, "el Mano juega primero")
	_expect(order[order.size() - 1] == state.porra_id, "el Porra queda a la izquierda del Mano (juega justo antes)")

	var other := LocalMatchService.new(_config)
	var same := other.new_match(4, names, 4242)
	_expect(same != null and same.mano_id == state.mano_id, "la misma semilla da el mismo Mano")

	var previous_mano := state.mano_id
	var previous_index := _seat_index(state, previous_mano)
	state.current_round.phase = RoundState.PHASE_ROUND_END
	service.start_next_round()
	var expected_mano := state.players[(previous_index + 1) % state.players.size()].id
	_expect(state.mano_id == expected_mano, "al cambiar de ronda el Mano pasa al siguiente jugador (antihorario)")
	_expect(state.current_round.turn_order[0] == state.mano_id, "en la ronda siguiente el nuevo Mano juega primero")
	_expect(state.porra_id == previous_mano, "el Porra de la ronda siguiente es el Mano anterior")


func _test_initial_joker() -> void:
	for test_seed in range(1, 400):
		var service := LocalMatchService.new(_config)
		var state := service.new_match(3, ["A", "B", "C"], test_seed)
		if state == null or state.current_round.phase != RoundState.PHASE_ACTION:
			continue
		var first := state.player_by_id(state.current_round.current_player_id())
		var held := first.card_by_id(state.current_round.taken_discard_id)
		_expect(held != null and held.is_joker(), "si el descarte inicial es joker, se lo queda el primer jugador")
		_expect(first.id == state.mano_id and first.hand.size() == 11, "el primer jugador (Mano) tiene 11 cartas con el joker")
		_expect(state.current_round.deck.discard_count() == 0, "el descarte queda vacío al llevarse el joker")
		_expect(not service.engine.can_discard_card(state, first.id, held.instance_id).ok, "no puede descartar de inmediato ese joker")
		return
	print("AVISO: ninguna de las semillas probadas abre con joker; prueba del joker inicial omitida.")


func _test_purchase() -> void:
	_test_purchase_one_by_one()
	_test_purchase_all_pass()
	_test_no_purchase_when_taking_discard()
	_test_purchase_two_players()
	_test_purchase_disabled()


# Compra del descarte: solo existe cuando el jugador en turno roba del MAZO; se avisa a los
# demás uno por uno en orden de turno; el primero que acepta compra (descarte + 1 de castigo)
# y el jugador en turno sigue su turno.
func _test_purchase_one_by_one() -> void:
	var service := _service_in_draw_phase(3)
	_expect(service != null, "compra: se crea una partida de 3 jugadores lista para robar")
	if service == null:
		return
	var state := service.state
	var order: Array[int] = state.current_round.turn_order
	var first: int = state.current_round.current_player_id()
	var first_index := order.find(first)
	var second: int = order[(first_index + 1) % order.size()]
	var third: int = order[(first_index + 2) % order.size()]
	var offered_card_id: StringName = state.current_round.deck.peek_discard().instance_id

	_expect(_is_rejected(service.buy_discard(second)), "compra: antes de que el jugador en turno robe nadie puede comprar")
	_expect(_is_rejected(service.reject_discard(second)), "compra: tampoco se puede rechazar antes del robo")

	var draw_events := service.draw(first)
	_expect(service.phase() == RoundState.PHASE_PURCHASE, "compra: robar del mazo abre la ventana de compra")
	_expect(service.purchase_player_id() == second, "compra: el aviso va primero al jugador que sigue en orden de turno")
	_expect(int(_event_data(draw_events, Events.PURCHASE_OFFERED).get("player_id", -1)) == second, "compra: PURCHASE_OFFERED avisa a quien le toca")
	_expect(state.player_by_id(first).hand.size() == 11, "compra: el jugador en turno ya tiene la carta del mazo")

	var first_card_id: StringName = state.player_by_id(first).hand[0].instance_id
	_expect(_is_rejected(service.discard(first, first_card_id)), "compra: el jugador en turno no puede descartar mientras se decide la compra")
	_expect(_is_rejected(service.take_discard(first)), "compra: el jugador en turno ya no puede tomar el descarte")
	_expect(_is_rejected(service.buy_discard(third)), "compra: el tercero no puede comprar antes de que le toque")
	_expect(_is_rejected(service.reject_discard(third)), "compra: el tercero no puede rechazar antes de que le toque")

	var pass_events := service.reject_discard(second)
	_expect(_has_event(pass_events, Events.DISCARD_PASSED), "compra: el segundo rechaza (DISCARD_PASSED)")
	_expect(int(_event_data(pass_events, Events.PURCHASE_OFFERED).get("player_id", -1)) == third, "compra: tras rechazar, se le avisa al siguiente en orden")
	_expect(service.phase() == RoundState.PHASE_PURCHASE and service.purchase_player_id() == third, "compra: la ventana sigue abierta para el tercero")
	_expect(_is_rejected(service.buy_discard(second)), "compra: quien ya rechazó no puede comprar después")

	var hand_before := state.player_by_id(third).hand.size()
	var draw_before := state.current_round.deck.draw_count()
	var discard_before := state.current_round.deck.discard_count()
	var buy_events := service.buy_discard(third)
	_expect(_has_event(buy_events, Events.CARD_PURCHASED), "compra: el tercero compra (CARD_PURCHASED)")
	_expect(state.player_by_id(third).hand.size() == hand_before + 2, "compra: el comprador recibe el descarte + 1 de castigo")
	_expect(state.player_by_id(third).has_card(offered_card_id), "compra: la carta comprada es la que estaba visible en el descarte")
	_expect(state.current_round.deck.discard_count() == discard_before - 1, "compra: se retira la carta visible del descarte")
	_expect(state.current_round.deck.draw_count() == draw_before - 1, "compra: la carta de castigo sale del mazo")
	var closed := _event_data(buy_events, Events.PURCHASE_CLOSED)
	_expect(bool(closed.get("bought", false)) and int(closed.get("buyer_id", -1)) == third, "compra: PURCHASE_CLOSED indica quién compró")
	_expect(service.phase() == RoundState.PHASE_ACTION and service.current_player_id() == first, "compra: el jugador en turno continúa su turno")
	_expect(service.purchase_player_id() == -1, "compra: ya no hay nadie por decidir")
	_expect(_is_rejected(service.buy_discard(second)), "compra: solo se compra una vez por turno")

	var finish_events := service.discard(first, first_card_id)
	_expect(not _is_rejected(finish_events), "compra: el jugador en turno puede descartar y terminar su turno")
	_expect(service.current_player_id() == second and service.phase() == RoundState.PHASE_DRAW, "compra: el turno pasa al siguiente jugador")


# Si todos rechazan, nadie compra y el jugador en turno sigue su turno.
func _test_purchase_all_pass() -> void:
	var service := _service_in_draw_phase(3)
	if service == null:
		_expect(false, "compra (todos rechazan): se crea la partida")
		return
	var state := service.state
	var order: Array[int] = state.current_round.turn_order
	var first: int = state.current_round.current_player_id()
	var first_index := order.find(first)
	var second: int = order[(first_index + 1) % order.size()]
	var third: int = order[(first_index + 2) % order.size()]
	var discard_before := state.current_round.deck.discard_count()
	var second_hand := state.player_by_id(second).hand.size()
	var third_hand := state.player_by_id(third).hand.size()

	service.draw(first)
	service.reject_discard(second)
	var last_events := service.reject_discard(third)
	var closed := _event_data(last_events, Events.PURCHASE_CLOSED)
	_expect(_has_event(last_events, Events.PURCHASE_CLOSED) and not bool(closed.get("bought", true)), "compra (todos rechazan): se cierra la ventana sin compra")
	_expect(service.phase() == RoundState.PHASE_ACTION and service.current_player_id() == first, "compra (todos rechazan): el jugador en turno sigue su turno")
	_expect(state.current_round.deck.discard_count() == discard_before, "compra (todos rechazan): el descarte no cambia")
	_expect(state.player_by_id(second).hand.size() == second_hand and state.player_by_id(third).hand.size() == third_hand, "compra (todos rechazan): las manos no cambian")
	_expect(_is_rejected(service.buy_discard(second)), "compra (todos rechazan): la ventana ya cerró")


# Si el jugador en turno toma el descarte (no el mazo), nadie puede comprar.
func _test_no_purchase_when_taking_discard() -> void:
	var service := _service_in_draw_phase(3)
	if service == null:
		_expect(false, "compra (tomar descarte): se crea la partida")
		return
	var state := service.state
	var order: Array[int] = state.current_round.turn_order
	var first: int = state.current_round.current_player_id()
	var second: int = order[(order.find(first) + 1) % order.size()]
	var events := service.take_discard(first)
	_expect(not _has_event(events, Events.PURCHASE_OFFERED), "compra (tomar descarte): no se ofrece compra")
	_expect(service.phase() == RoundState.PHASE_ACTION and service.purchase_player_id() == -1, "compra (tomar descarte): pasa directo a ACTION")
	_expect(_is_rejected(service.buy_discard(second)), "compra (tomar descarte): nadie puede comprar")


func _test_purchase_two_players() -> void:
	var service := _service_in_draw_phase(2)
	if service == null:
		_expect(false, "compra (2 jugadores): se crea la partida")
		return
	var state := service.state
	var order: Array[int] = state.current_round.turn_order
	var first: int = state.current_round.current_player_id()
	var second: int = order[(order.find(first) + 1) % order.size()]
	var before_hand := state.player_by_id(second).hand.size()
	service.draw(first)
	_expect(service.purchase_player_id() == second, "compra (2 jugadores): se le avisa al otro jugador")
	var events := service.buy_discard(second)
	_expect(_has_event(events, Events.CARD_PURCHASED), "compra (2 jugadores): la compra se ejecuta")
	_expect(state.player_by_id(second).hand.size() == before_hand + 2, "compra (2 jugadores): entrega descarte + castigo")
	_expect(service.phase() == RoundState.PHASE_ACTION and service.current_player_id() == first, "compra (2 jugadores): el que robó sigue su turno")


func _test_purchase_disabled() -> void:
	var config := RulesConfig.new()
	config.allow_discard_purchase = false
	var service := _service_in_draw_phase(3, config)
	if service == null:
		_expect(false, "compra desactivada: se crea la partida")
		return
	var events := service.draw(service.current_player_id())
	_expect(not _has_event(events, Events.PURCHASE_OFFERED) and service.phase() == RoundState.PHASE_ACTION, "compra desactivada: robar del mazo pasa directo a ACTION")


# Partida lista para que el primer jugador robe (el descarte inicial no es joker).
func _service_in_draw_phase(player_count: int, config: RulesConfig = null) -> LocalMatchService:
	var names: Array = []
	for i in range(player_count):
		names.append("J%d" % (i + 1))
	for test_seed in range(12345, 12445):
		var service := LocalMatchService.new(config if config != null else _config)
		var state := service.new_match(player_count, names, test_seed)
		if state != null and state.current_round.phase == RoundState.PHASE_DRAW and state.current_round.deck.peek_discard() != null:
			return service
	return null


func _has_event(events: Array, event_type: StringName) -> bool:
	for event in events:
		if StringName(str(event.get("type", ""))) == event_type:
			return true
	return false


func _is_rejected(events: Array) -> bool:
	return _has_event(events, Events.COMMAND_REJECTED)


func _event_data(events: Array, event_type: StringName) -> Dictionary:
	for event in events:
		if StringName(str(event.get("type", ""))) == event_type:
			var data: Variant = event.get("data", {})
			return data if data is Dictionary else {}
	return {}


func _seat_index(state: MatchState, player_id: int) -> int:
	for i in range(state.players.size()):
		if state.players[i].id == player_id:
			return i
	return -1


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
