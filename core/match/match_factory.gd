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

	for p in state.players:
		p.reset_for_new_round()

	var seated := _rotate(competing, number)
	_deal(deck, seated)
	if deck.open_discard() == null:
		push_error("MatchFactory: no se pudo abrir el descarte inicial.")
		return null

	var turn_order: Array[int] = []
	for p in seated:
		turn_order.append(p.id)

	var is_final_duel := competing.size() == 2 # Duelo final: se juega siempre como Rommy 500
	var new_round := RoundState.new(number, config.requirement_for_round(number, is_final_duel), turn_order, deck)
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


# Rota el orden de asientos para que cada ronda empiece un jugador distinto:
# la ronda 1 empieza el primero, la 2 el segundo, etc. (vuelve al primero al dar la vuelta)
func _rotate(competing: Array[PlayerState], number: int) -> Array[PlayerState]:
	var rotated: Array[PlayerState] = []
	var offset := (number - 1) % competing.size()
	for k in range(competing.size()):
		rotated.append(competing[(offset + k) % competing.size()])
	return rotated
