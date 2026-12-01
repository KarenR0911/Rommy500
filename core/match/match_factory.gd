class_name MatchFactory
extends RefCounted
## ============================================================================
## CLASE: MatchFactory (Equivalente en HTML: core/match/match_factory.gd)
## CAPA: Dominio (construcción de estado)
## ORIGEN MIGRADO:
##   - `Domain of Fire: Game.py` (creación de partida y reparto)
##   - `The Wheel: Mesa` (`logica_juego/mesa.py`, preparación de ronda)
##  Responsabilidad:
##   Es el único lugar que sabe el orden de arranque: crea los jugadores, construye
##   el mazo de la ronda, reparte las manos, abre el descarte y deja a
##   `MatchState` listo para jugar. Así `MatchState`, `RoundState` y `PlayerState`
##   siguen siendo datos puros (no conocen reglas, mazos ni configuración).
## CONEXIONES:
##   - Crea y modifica `MatchState`, `RoundState` y `PlayerState`.
##   - Usa `RulesConfig` (tamaño de mano, jugadores y patrón de ronda) y
##     `DeckFactory` (arma y baraja el mazo con semilla).
##   - Llamada por `LocalMatchService`/servidor para empezar la partida, y por
##     `RulesEngine.start_next_round()` para empezar cada ronda siguiente.
##   - No emite eventos: quien la llama crea `Events.ROUND_STARTED` con
##     `state.current_round.to_view()` como datos.
## ============================================================================


# ----------------------------------------------------------------------------
# CONSTANTES DE ARRANQUE
# La semilla de cada ronda se deriva de la maestra: así una partida completa
# se puede reproducir (cliente, servidor y tests) conociendo solo `master_seed`.
# ----------------------------------------------------------------------------

const ROUND_SEED_STRIDE: int = 1009 # Salto entre semillas de rondas consecutivas (número primo para evitar patrones).
const ROLE_DRAW_MAX_ATTEMPTS: int = 20 # Vueltas máximas del sorteo de roles cuando hay empates por puntaje.


var config: RulesConfig = null ## Reglamento: tamaño de mano, límites de jugadores y patrón de bajada por ronda.
var deck_factory: DeckFactory = null ## Fábrica de mazos (decide cuántos mazos usar y los baraja con semilla).
var _rng := RandomNumberGenerator.new() ## Solo se usa cuando quien llama no entrega semilla o id (partidas locales).


func _init(p_config: RulesConfig, p_deck_factory: DeckFactory) -> void:
	config = p_config
	deck_factory = p_deck_factory
	_rng.randomize()


# ----------------------------------------------------------------------------
# Metodos de creación
# ----------------------------------------------------------------------------

# Convierte una lista de nombres en las entradas que espera `create_match` (ids 1..n, útil en modo local)
static func entries_from_names(names: Array) -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	for i in range(names.size()):
		entries.append({"id": i + 1, "name": str(names[i])})
	return entries


# Crea una partida lista para jugar (con la ronda 1 repartida). Cada entrada de
# `player_entries` es {"id": int, "name": String}; el asiento es su posición en la lista.
# `master_seed`, `match_id` y `created_at` los decide quien llama (servidor/tests);
# si se omiten (0 / vacío) se generan aquí. Retorna null si los datos no son válidos.
func create_match(
	player_entries: Array[Dictionary],
	master_seed: int = 0,
	match_id: StringName = &"",
	created_at: int = 0
) -> MatchState:
	if player_entries.size() < config.min_players or player_entries.size() > config.max_players:
		push_error("MatchFactory: el reglamento exige entre %d y %d jugadores." % [config.min_players, config.max_players])
		return null

	var state := MatchState.new(
		match_id if match_id != &"" else StringName("match_%d" % _rng.randi()),
		config.version,
		master_seed if master_seed != 0 else _rng.randi_range(1, 2147483647),
		created_at if created_at != 0 else int(Time.get_unix_time_from_system())
	)
	for i in range(player_entries.size()):
		var entry: Dictionary = player_entries[i]
		var player := PlayerState.new(int(entry.get("id", i + 1)), str(entry.get("name", "")), i)
		if not state.add_player(player):
			push_error("MatchFactory: id de jugador repetido (%d)." % player.id)
			return null

	_draw_roles(state)
	if start_round(state, 1) == null:
		return null
	return state


# Prepara la ronda `number` y la deja como `state.current_round` (marca la partida en `PLAYING`).
# Orden: validar -> barajar -> limpiar jugadores -> repartir -> abrir descarte -> armar la ronda.
# Retorna null si no se puede empezar (las comprobaciones de jugadores y cartas se hacen
# antes de modificar a los jugadores).
func start_round(state: MatchState, number: int) -> RoundState:
	var competing := state.active_players()
	if competing.size() < 2:
		push_error("MatchFactory: hacen falta al menos 2 jugadores en competencia para empezar una ronda.")
		return null

	var deck: DeckState = deck_factory.build(config, competing.size(), state.master_seed + number * ROUND_SEED_STRIDE)
	if deck.draw_pile.size() < competing.size() * config.hand_size + 1: # +1: la carta inicial del descarte
		push_error("MatchFactory: el mazo no tiene cartas suficientes para repartir.")
		return null

	# Roles: la primera ronda usa el Mano del sorteo; en las siguientes el rol pasa al
	# siguiente jugador en competencia en sentido antihorario (el orden de los turnos).
	# El Mano juega primero (queda a la derecha del Porra, que es quien reparte).
	var mano_id := state.mano_id
	if state.current_round != null or not _is_in(competing, mano_id):
		mano_id = _next_mano_id(state, competing)

	for p in state.players:
		p.reset_for_new_round()

	var seated := _rotate_from(competing, mano_id)
	var porra_id := _left_of(seated, mano_id)
	_deal(deck, seated)
	if deck.open_discard() == null:
		push_error("MatchFactory: no se pudo abrir el descarte inicial.")
		return null

	# Si la carta que se voltea es un joker, se la queda el jugador con el primer turno.
	var kept_joker: CardInstance = null
	var top_card := deck.peek_discard()
	if top_card != null and top_card.is_joker():
		kept_joker = deck.take_discard()
		seated[0].add_card(kept_joker)

	var turn_order: Array[int] = []
	for p in seated:
		turn_order.append(p.id)

	# Solo es duelo final si una partida mayor quedó reducida a 2 jugadores.
	# Una partida creada con 2 jugadores comienza en la ronda 1 con su patrón normal.
	var is_final_duel := competing.size() == 2 and state.players.size() > 2
	var new_round := RoundState.new(number, config.requirement_for_round(number, is_final_duel), turn_order, deck)
	if kept_joker != null:
		# El joker hace de carta robada: arranca directo en la fase de acción (debe descartar
		# una carta, pero no puede ser ese mismo joker).
		new_round.phase = RoundState.PHASE_ACTION
		new_round.taken_discard_id = kept_joker.instance_id
	state.mano_id = mano_id
	state.porra_id = porra_id
	state.current_round = new_round
	state.status = MatchState.STATUS_PLAYING
	return new_round


# ----------------------------------------------------------------------------
# Metodos internos de arranque
# ----------------------------------------------------------------------------

# Reparte `hand_size` cartas a cada jugador, UNA por vuelta (el orden es parte del
# reglamento: cliente y servidor deben repartir igual para que la semilla reproduzca la partida)
func _deal(deck: DeckState, seated: Array[PlayerState]) -> void:
	for _vuelta in range(config.hand_size):
		for p in seated:
			p.add_card(deck.draw())


# Sorteo inicial de roles: cada jugador saca una carta al azar (con la semilla de la partida)
# y quien saque la de mayor puntaje es el Mano. Los empatados vuelven a sacar entre ellos.
# El Porra es el jugador a la izquierda del Mano (el que juega justo antes que él).
func _draw_roles(state: MatchState) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = state.master_seed
	var contenders: Array[PlayerState] = []
	contenders.assign(state.players)
	for _attempt in range(ROLE_DRAW_MAX_ATTEMPTS):
		var deck := deck_factory.build(config, contenders.size(), rng.randi_range(1, 2147483647))
		var best_points := -1
		var tied: Array[PlayerState] = []
		for p in contenders:
			var card := deck.draw()
			if card == null:
				continue
			state.role_draw[p.id] = String(card.definition_id())
			if card.points() > best_points:
				best_points = card.points()
				tied.clear()
				tied.append(p)
			elif card.points() == best_points:
				tied.append(p)
		if tied.is_empty():
			break
		contenders = tied
		if contenders.size() == 1:
			break
	# Si tras todos los intentos sigue habiendo empate gana el de menor asiento (determinista)
	state.mano_id = contenders[0].id
	state.porra_id = _left_of(state.players, state.mano_id)


# Id del jugador a la izquierda de `player_id` en `order` (el anterior en el orden de turnos)
func _left_of(order: Array[PlayerState], player_id: int) -> int:
	for i in range(order.size()):
		if order[i].id == player_id:
			return order[posmod(i - 1, order.size())].id
	return -1


# True si `player_id` está entre los jugadores de la lista
func _is_in(players: Array[PlayerState], player_id: int) -> bool:
	for p in players:
		if p.id == player_id:
			return true
	return false


# Mano de la ronda siguiente: el siguiente jugador en competencia después del Mano anterior,
# recorriendo los asientos en el orden de turnos (sentido antihorario).
func _next_mano_id(state: MatchState, competing: Array[PlayerState]) -> int:
	var previous := -1
	for i in range(state.players.size()):
		if state.players[i].id == state.mano_id:
			previous = i
	if previous == -1:
		return competing[0].id
	for step in range(1, state.players.size() + 1):
		var candidate := state.players[(previous + step) % state.players.size()]
		if _is_in(competing, candidate.id):
			return candidate.id
	return competing[0].id


# Orden de turnos de la ronda: empieza el Mano y sigue el orden de asientos
func _rotate_from(competing: Array[PlayerState], first_id: int) -> Array[PlayerState]:
	var offset := 0
	for i in range(competing.size()):
		if competing[i].id == first_id:
			offset = i
	var rotated: Array[PlayerState] = []
	for k in range(competing.size()):
		rotated.append(competing[(offset + k) % competing.size()])
	return rotated
