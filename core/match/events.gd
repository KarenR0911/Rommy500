class_name Events
extends RefCounted
## ============================================================================
## CLASE: Events (Equivalente en HTML: core/match/events.gd)
## CAPA: Datos puros
## ORIGEN MIGRADO:
##   - Sin equivalente directo: en `Domain of Fire` y `The Wheel` los avisos se imprimían por consola.
##  Responsabilidad:
##   Catálogo de los tipos de evento que el motor reporta tras aplicar un comando
##   (hechos ocurridos en la partida) y fábrica de su diccionario.
## CONEXIONES:
##   - Producidos por `RulesEngine.apply()` y `MatchFactory`.
##   - Reenviados por `MatchService` (que les asigna `seq`) hacia `TableController`.
##   - `TableController` los usa solo para sonido y animación: la verdad del
##     estado siempre se lee del snapshot (`MatchState.to_view()`).
## ============================================================================


# ----------------------------------------------------------------------------
# CONSTANTES DE TIPO DE EVENTO
# Se usa StringName (&"...") igual que en `MatchState` y `RoundState`, para
# comparar tipos de forma consistente en todo el proyecto.
# ----------------------------------------------------------------------------

# Ciclo de vida de la partida y del turno
const MATCH_STARTED := &"MATCH_STARTED" # La partida fue creada y comienza.
const ROUND_STARTED := &"ROUND_STARTED" # Comienza una ronda (ya repartida y con el descarte abierto).
const TURN_CHANGED := &"TURN_CHANGED" # El turno pasó a otro jugador.
const ROUND_ENDED := &"ROUND_ENDED" # La ronda terminó (incluye puntos y eliminados).
const MATCH_ENDED := &"MATCH_ENDED" # La partida terminó (incluye al ganador).

# Mazo, mesa y comodines
const CARD_DRAWN := &"CARD_DRAWN" # Un jugador robó del mazo.
const DISCARD_TAKEN := &"DISCARD_TAKEN" # Un jugador tomó la carta superior del descarte.
const DECK_RECYCLED := &"DECK_RECYCLED" # El descarte se barajó para reponer el mazo.
const MELDS_PLAYED := &"MELDS_PLAYED" # Un jugador se bajó (primera bajada o jugadas sueltas).
const MELD_UPDATED := &"MELD_UPDATED" # Una jugada de la mesa cambió (extensión o comodín movido).
const JOKER_REPLACED := &"JOKER_REPLACED" # Un comodín de la mesa fue reemplazado por su carta natural.
const JOKER_MOVED := &"JOKER_MOVED" # Un comodín pasó al otro extremo de una seguidilla.
const CARD_PURCHASED := &"CARD_PURCHASED" # Alguien compró el descarte tras el robo del jugador en turno (+1 carta de castigo del mazo).
const DISCARD_PASSED := &"DISCARD_PASSED" # Un jugador rechazó comprar el descarte (se le pregunta al siguiente en orden de turno).
const PURCHASE_OFFERED := &"PURCHASE_OFFERED" # AVISO: se le pregunta a un jugador si compra el descarte (datos: `player_id`, `card`, `turn_player_id`).
const PURCHASE_CLOSED := &"PURCHASE_CLOSED" # La ventana de compra terminó (alguien compró o todos rechazaron) y el jugador en turno sigue su turno.
const CARD_DISCARDED := &"CARD_DISCARDED" # Un jugador descartó (cierra su turno).
const JOKER_BURNED := &"JOKER_BURNED" # Un comodín salió del juego ("quemar el mono").

# Validación
const COMMAND_REJECTED := &"COMMAND_REJECTED" # El comando no es válido (no cambia el estado ni se difunde a todos).


# ----------------------------------------------------------------------------
# Metodos de creación
# ----------------------------------------------------------------------------

# Crea el diccionario de un evento (apto para JSON). El número de secuencia
# (`seq`) NO se asigna aquí: lo añade `MatchService` al emitir el evento.
static func create(event_type: StringName, data: Dictionary = {}) -> Dictionary:
	return {"type": event_type, "data": data}
