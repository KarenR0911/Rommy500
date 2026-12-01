class_name PlayerState
extends RefCounted
## ============================================================================
## CLASE: PlayerState (Equivalente en HTML: core/match/player_state.gd)
## CAPA: Datos puros
## ORIGEN MIGRADO:
##   - `Domain of Fire: Player.py` (estado del jugador)
##   - `The Wheel: Jugador` (`logica_juego/jugador.py`)
##  Responsabilidad:
##   Guarda todo lo de un jugador dentro de la partida: identidad, asiento, mano,
##   puntajes, si ya se bajó en la ronda y su estado de conexión/eliminación.
## CONEXIONES:
##   - Contenido por `MatchState.players` (única lista de jugadores; `RoundState`
##     solo guarda sus ids en `turn_order`).
##   - Posee `CardInstance[]` (su mano) y se reconstruye con `CardCatalog`.
##   - Mutado exclusivamente por `RulesEngine.apply()` y `MatchFactory`.
##   - Proyectado por `to_view()`: solo el dueño ve su mano; los demás ven
##     únicamente cuántas cartas tienen.
## ============================================================================


var id: int = 0 ## Identificador único del jugador en la partida.
var name: String = "" ## Nombre visible del jugador.
var seat: int = 0 ## Posición en la mesa (define el orden de turnos y el desempate).
var hand: Array[CardInstance] = [] ## Cartas en la mano, en orden de reparto (el orden visual lo lleva la UI).
var score: int = 0 ## Puntaje acumulado de la partida.
var round_score: int = 0 ## Puntos sumados en la última ronda (se conserva hasta que empieza la siguiente).
var is_down: bool = false ## Si ya cumplió el patrón de bajada de la ronda actual.
var connected: bool = true ## Si tiene conexión activa (no lo saca de la partida, solo del turno).
var eliminated: bool = false ## Si llegó al puntaje de eliminación y pasó a espectador.


func _init(p_id: int = 0, p_name: String = "", p_seat: int = 0) -> void:
	id = p_id
	name = p_name if not p_name.is_empty() else "Jugador %d" % p_id
	seat = p_seat


# ----------------------------------------------------------------------------
# Metodos de estado
# ----------------------------------------------------------------------------

# True si sigue en competencia (no eliminado), esté conectado o no
func is_active() -> bool:
	return not eliminated


# True si puede recibir turno ahora mismo (en competencia y conectado)
func can_play() -> bool:
	return not eliminated and connected


# Prepara al jugador para una ronda nueva (la fábrica la llama al repartir)
func reset_for_new_round() -> void:
	hand.clear()
	is_down = false
	round_score = 0


# ----------------------------------------------------------------------------
# Metodos de la mano
# ----------------------------------------------------------------------------

# Suma los puntos de las cartas que le quedan en la mano
func hand_points() -> int:
	var total_points: int = 0
	for card in hand:
		total_points += card.points()
	return total_points


# Agrega una carta a la mano y la marca como suya (zona HAND, dueño = este jugador); ignora null
func add_card(card: CardInstance) -> void:
	if card != null:
		card.move_to(CardInstance.ZONE_HAND, id)
		hand.append(card)


# Quita y retorna la carta con ese id, o null si no está en la mano.
# Quien la reciba (mesa, descarte) debe actualizar su zona con `move_to`.
func remove_card(card_id: StringName) -> CardInstance:
	var index := _index_of(card_id)
	if index == -1:
		return null
	return hand.pop_at(index)


# True si la carta está en la mano
func has_card(card_id: StringName) -> bool:
	return _index_of(card_id) != -1


# Retorna la carta de la mano con ese id (sin quitarla), o null si no está
func card_by_id(card_id: StringName) -> CardInstance:
	var index := _index_of(card_id)
	return hand[index] if index != -1 else null


# Posición de la carta en la mano, o -1 si no está
func _index_of(card_id: StringName) -> int:
	for i in range(hand.size()):
		if hand[i].instance_id == card_id:
			return i
	return -1


#----------------------------------------------------------------------------
#Metodos para proyectar y serializar al jugador (para UI/red)
#----------------------------------------------------------------------------

# Proyecta al jugador para quien mira: solo su dueño recibe la clave "hand";
# los demás reciben únicamente "hand_size" (nunca ids ni datos de sus cartas)
func to_view(for_player_id: int) -> Dictionary:
	var view := {
		"id": id,
		"name": name,
		"seat": seat,
		"score": score,
		"round_score": round_score,
		"is_down": is_down,
		"connected": connected,
		"eliminated": eliminated,
		"hand_size": hand.size(),
	}
	if id == for_player_id:
		var hand_view: Array[Dictionary] = []
		for card in hand:
			hand_view.append(card.to_view())
		view["hand"] = hand_view
	return view


# Serializa al jugador completo (incluida su mano) a Dictionary compatible con JSON
func to_dict() -> Dictionary:
	var hand_serialized: Array[Dictionary] = []
	for card in hand:
		hand_serialized.append(card.to_dict())
	return {
		"id": id,
		"name": name,
		"seat": seat,
		"hand": hand_serialized,
		"score": score,
		"round_score": round_score,
		"is_down": is_down,
		"connected": connected,
		"eliminated": eliminated,
	}


# Reconstruye un jugador desde un Dictionary guardado (las cartas se recrean con `catalog`)
static func from_dict(data: Dictionary, catalog: CardCatalog) -> PlayerState:
	var player := PlayerState.new(
		int(data.get("id", 0)),
		str(data.get("name", "")),
		int(data.get("seat", 0))
	)
	player.score = int(data.get("score", 0))
	player.round_score = int(data.get("round_score", 0))
	player.is_down = bool(data.get("is_down", false))
	player.connected = bool(data.get("connected", true))
	player.eliminated = bool(data.get("eliminated", false))

	for card_data in data.get("hand", []):
		if card_data is Dictionary:
			player.hand.append(CardInstance.from_dict(card_data, catalog))

	return player
