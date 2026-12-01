extends SceneTree
## tests/table_smoke.gd
## Carga la mesa real, roba, selecciona una carta, descarta y comprueba el cambio de turno.
##   godot --headless -s tests/table_smoke.gd

var _failures: int = 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var game_config := root.get_node_or_null("GameConfig")
	if game_config != null:
		game_config.local_player_count = 4
	var packed: PackedScene = load("res://ui/screens/table/table.tscn")
	var table = packed.instantiate()
	root.add_child(table)
	await process_frame

	var service: LocalMatchService = table.service
	_expect(service != null and service.state != null, "la mesa crea la partida")
	if service == null or service.state == null:
		_finish()
		return

	var first_player := service.current_player_id()
	# Si el descarte inicial era un joker, el primer jugador ya lo tiene y arranca en ACTION
	if service.phase() == RoundState.PHASE_DRAW:
		table.call("_on_draw")
		await process_frame
	_expect(service.phase() == RoundState.PHASE_ACTION, "robar cambia la fase a ACTION")
	_expect(service.state.player_by_id(first_player).hand.size() == 11, "robar agrega una carta a la mano")

	var card_id: StringName = &""
	for candidate in service.state.player_by_id(first_player).hand:
		if candidate.instance_id != service.state.current_round.taken_discard_id:
			card_id = candidate.instance_id
			break
	table.hand_view.call("_on_card_clicked", card_id)
	table.call("_on_discard_card")
	await process_frame
	_expect(service.current_player_id() != first_player, "descartar pasa el turno")
	_expect(service.phase() == RoundState.PHASE_DRAW, "el siguiente turno empieza en DRAW")

	table.queue_free()
	await process_frame
	_finish()


func _finish() -> void:
	if _failures == 0:
		print("OK: smoke test de mesa pasado.")
		quit(0)
	else:
		push_error("FALLARON %d comprobaciones de mesa." % _failures)
		quit(1)


func _expect(condition: bool, label: String) -> void:
	if condition:
		print("OK: " + label)
	else:
		_failures += 1
		push_error("FALLO: " + label)
