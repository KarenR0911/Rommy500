class_name MatchState
extends RefCounted
## ============================================================================
## CLASE: MatchState (Equivalente en HTML: core/match/match_state.gd)
## CAPA: Datos puros
## ORIGEN MIGRADO:
##   - `Domain of Fire: Game.py`
##   - `The Wheel: Mesa` (`logica_juego/mesa.py`)
##  Responsabilidad:
##   Almacena el estado completo de la partida en curso: ID de partida, versión de reglas,
##   jugadores sentados, ronda en curso y estado macro de la partida.
## CONEXIONES:
##   - Posee `PlayerState[]` (única lista de jugadores) y `RoundState`.
##   - Creada por `MatchFactory`, que decide el id, la semilla y la fecha de
##     creación (esta clase no lee el reloj, así los tests son deterministas).
##   - Mutada exclusivamente por `RulesEngine.apply()`.
##   - Proyectada por `to_view()` para que `TableController` y
##     `TableScreen` pinten el estado sin tocar las referencias internas.
##   - `master_seed` nunca se incluye en `to_view()`: con ella se podría calcular
##     el orden del mazo. Solo viaja en `to_dict()` (guardado y servidor).
## ============================================================================


# ----------------------------------------------------------------------------
# CONSTANTES DE ESTADO DE LA PARTIDA
# Se usa StringName (&"...") en lugar de String normal porque en Godot 4 las
# comparaciones de StringName se resuelven por referencia interna (más rápido).
# El fin de una ronda NO es un estado de la partida: lo indica `RoundState.phase`.
# ----------------------------------------------------------------------------

const STATUS_WAITING := &"WAITING" # La partida está en sala de espera, sin iniciar (ej. esperando jugadores).
const STATUS_PLAYING := &"PLAYING" # La partida está en curso (al menos una ronda activa y jugadores en competencia).
const STATUS_FINISHED := &"FINISHED" # La partida ha terminado.


var match_id: StringName = &"" ## Identificador único de la partida (ej. "match_123456789").
var rules_version: StringName = &"v1" ## Versión del reglamento con el que se creó la partida (ej. "v1", "v2").
var players: Array[PlayerState] = [] ## Lista ordenada de `PlayerState` sentados en la partida (incluye eliminados, para la tabla de puntos).
var master_seed: int = 0 ## Semilla maestra de la partida (a partir de ella se deriva la semilla de cada ronda).
var current_round: RoundState = null ## Estado de la ronda actualmente en curso (null si no hay ronda activa).
var status: StringName = STATUS_WAITING ## Estado macro de la partida (`WAITING`, `PLAYING`, `FINISHED`).
var winner_id: int = -1 ## ID del jugador ganador definitivo de la partida (-1 si aún no termina).
var created_at: int = 0 ## Timestamp de creación de la partida (segundos desde epoch, UTC).
var mano_id: int = -1 ## Rol Mano de la ronda actual: sacó la carta de mayor puntaje al inicio y juega primero (-1 sin definir).
var porra_id: int = -1 ## Rol Porra de la ronda actual: está a la izquierda del Mano y reparte (-1 sin definir).
var role_draw: Dictionary = {} ## Sorteo inicial de roles: {id de jugador: id de la carta que sacó}.


func _init(
	p_match_id: StringName = &"",
	p_rules_version: StringName = &"v1",
	p_master_seed: int = 0,
	p_created_at: int = 0
) -> void:
	match_id = p_match_id
	rules_version = p_rules_version
	master_seed = p_master_seed
	created_at = p_created_at
	status = STATUS_WAITING


# ----------------------------------------------------------------------------
# Metodos de jugadores
# ----------------------------------------------------------------------------

# Helper para registrar jugadores en sala de espera sin duplicar IDs (rechaza null y partidas ya iniciadas)
func add_player(new_player: PlayerState) -> bool:
	if new_player == null or status != STATUS_WAITING:
		return false
	if player_by_id(new_player.id) != null:
		return false
	players.append(new_player)
	return true


# Busca un jugador por su ID único
func player_by_id(id: int) -> PlayerState:
	for p in players:
		if p.id == id:
			return p
	return null


# Retorna los jugadores que siguen en competencia (no eliminados), estén o no conectados.
# Un jugador desconectado NO sale de la partida: solo deja de recibir turno (ver `playable_ids`).
func active_players() -> Array[PlayerState]:
	var active: Array[PlayerState] = []
	for p in players:
		if p.is_active():
			active.append(p)
	return active


# Retorna los ids de los jugadores que pueden recibir turno ahora (en competencia y conectados)
func playable_ids() -> Array[int]:
	var ids: Array[int] = []
	for p in players:
		if p.can_play():
			ids.append(p.id)
	return ids


# ----------------------------------------------------------------------------
# Metodos de turno y estado
# ----------------------------------------------------------------------------

# Retorna el jugador que tiene el turno (null si no hay ronda en curso)
func current_player() -> PlayerState:
	if current_round == null:
		return null
	return player_by_id(current_round.current_player_id())


# True si ese jugador puede actuar ahora: existe, puede jugar y es su turno
func can_act(player_id: int) -> bool:
	var player := player_by_id(player_id)
	if player == null or not player.can_play() or current_round == null:
		return false
	return current_round.can_act(player_id)


# True si la partida finalizó o si solo queda un jugador en competencia
func is_over() -> bool:
	if status == STATUS_FINISHED:
		return true
	return status != STATUS_WAITING and players.size() > 1 and active_players().size() <= 1


# Marca la partida como terminada y registra al ganador (único punto que escribe ambos campos)
func finish(p_winner_id: int) -> void:
	status = STATUS_FINISHED
	winner_id = p_winner_id


#----------------------------------------------------------------------------
#Metodos para proyectar el estado de la partida a un jugador específico (para UI/red)
#----------------------------------------------------------------------------

# Proyecta el estado seguro para la UI/red delegando la privacidad a PlayerState y RoundState
func to_view(for_player_id: int) -> Dictionary:
	var players_view: Array[Dictionary] = []
	for p in players:
		players_view.append(p.to_view(for_player_id))

	return {
		"match_id": match_id,
		"rules_version": rules_version,
		"status": status,
		"winner_id": winner_id,
		"created_at": created_at,
		"viewer_id": for_player_id,
		"mano_id": mano_id,
		"porra_id": porra_id,
		"role_draw": role_draw.duplicate(),
		"players": players_view,
		"round": current_round.to_view() if current_round != null else {},
	}


#----------------------------------------------------------------------------
#Metodos para serializar y reconstruir la partida (guardado/replay/servidor)
#----------------------------------------------------------------------------

# Serializa la partida completa a Dictionary (compatible con JSON). Incluye datos ocultos
# (manos, orden del mazo, semilla): usar solo para guardado, nunca para enviar a un jugador.
func to_dict() -> Dictionary:
	var players_serialized: Array[Dictionary] = []
	for p in players:
		players_serialized.append(p.to_dict())

	return {
		"match_id": String(match_id),
		"rules_version": String(rules_version),
		"master_seed": master_seed,
		"status": String(status),
		"winner_id": winner_id,
		"created_at": created_at,
		"mano_id": mano_id,
		"porra_id": porra_id,
		"role_draw": role_draw.duplicate(),
		"players": players_serialized,
		"round": current_round.to_dict() if current_round != null else {},
	}


# Reconstruye la partida desde un Dictionary guardado (las cartas se recrean con `catalog`)
static func from_dict(data: Dictionary, catalog: CardCatalog) -> MatchState:
	var restored := MatchState.new(
		StringName(data.get("match_id", "")),
		StringName(data.get("rules_version", "v1")),
		int(data.get("master_seed", 0)),
		int(data.get("created_at", 0))
	)
	restored.status = StringName(data.get("status", STATUS_WAITING))
	restored.winner_id = int(data.get("winner_id", -1))
	restored.mano_id = int(data.get("mano_id", -1))
	restored.porra_id = int(data.get("porra_id", -1))
	var draw_data: Variant = data.get("role_draw", {})
	if draw_data is Dictionary:
		restored.role_draw = draw_data.duplicate()

	for p_data in data.get("players", []):
		if p_data is Dictionary:
			restored.players.append(PlayerState.from_dict(p_data, catalog))

	var round_data: Dictionary = data.get("round", {})
	if not round_data.is_empty():
		restored.current_round = RoundState.from_dict(round_data, catalog)

	return restored
