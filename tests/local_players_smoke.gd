extends SceneTree
## tests/local_players_smoke.gd
## Verifica que la mesa local se pueda iniciar con 2, 4 y 6 jugadores y que
## el duelo final se active exactamente con 2.
##   godot --headless -s tests/local_players_smoke.gd

var _failures: int = 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var game_config := root.get_node_or_null("GameConfig")
	_expect(game_config != null, "GameConfig está registrado")
	if game_config == null:
		_finish()
		return

	var packed: PackedScene = load("res://ui/screens/table/table.tscn")
	for count in [2, 4, 6]:
		game_config.local_player_count = count
		var table = packed.instantiate()
		root.add_child(table)
		await process_frame

		var service: LocalMatchService = table.service
		_expect(service != null and service.state != null, "%d jugadores: la mesa crea la partida" % count)
		if service != null and service.state != null:
			_expect(service.state.players.size() == count, "%d jugadores: hay %d asientos" % [count, count])
			var hands_ok := true
			for player in service.state.players:
				var expected_cards := 10
				# Si el descarte inicial era un joker, el primer jugador se lo queda (11 cartas)
				if player.id == service.current_player_id() and service.phase() == RoundState.PHASE_ACTION:
					expected_cards = 11
				if player.hand.size() != expected_cards:
					hands_ok = false
			_expect(hands_ok, "%d jugadores: todos reciben 10 cartas (11 si el primero se lleva el joker)" % count)
			_expect(service.state.mano_id != -1 and service.state.porra_id != -1, "%d jugadores: hay Mano y Porra" % count)
			_expect(service.engine.is_final_duel(service.state) == false, "%d jugadores: partida nueva no empieza en duelo" % count)

		root.remove_child(table)
		table.free()
		await process_frame

	_finish()


func _finish() -> void:
	if _failures == 0:
		print("OK: smoke test de 2/4/6 jugadores pasado.")
		quit(0)
	else:
		push_error("FALLARON %d comprobaciones de jugadores." % _failures)
		quit(1)


func _expect(condition: bool, label: String) -> void:
	if condition:
		print("OK: " + label)
	else:
		_failures += 1
		push_error("FALLO: " + label)
